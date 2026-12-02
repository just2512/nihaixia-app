package com.nihaisha.nihaisha_app

import android.os.Debug
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.EmbeddingEngine
import com.google.ai.edge.litertlm.EmbeddingEngineConfig
import com.google.ai.edge.litertlm.EmbeddingOptions
import com.google.ai.edge.litertlm.InputData
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.abs
import kotlin.math.sqrt
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Find N2 device TRACE for the LiteRT-LM 0.18.0 Embedding API.
 *
 * This is an instrumented (`androidTest`) probe, not a JVM unit test and not a
 * Mock test. It loads the real `.litertlm` bundle through the native SDK and
 * records actual output values. It asserts only hard invariants (finite values,
 * batch cardinality, L2 norm under `normalize=true`, SDK lifecycle exceptions);
 * it does not preset any unverified dimension or performance claim.
 *
 * The model must be placed in the target app's external files directory, which
 * the instrumented app process can read. Do not point the app process at the
 * shell-only /data/local/tmp directory.
 *
 * Example:
 *   adb shell mkdir -p /sdcard/Android/data/com.nihaisha.nihaisha_app/files
 *   adb push embeddinggemma-2-text-270m.litertlm /sdcard/Android/data/com.nihaisha.nihaisha_app/files/
 *   adb shell am instrument -w -e modelPath /sdcard/Android/data/com.nihaisha.nihaisha_app/files/embeddinggemma-2-text-270m.litertlm \
 *       com.nihaisha.nihaisha_app.test/androidx.test.runner.AndroidJUnitRunner
 * If `modelPath` is absent it falls back to the same app-readable directory
 * returned by targetContext.getExternalFilesDir(null).
 *
 * Build wiring: Remote owns the AndroidJUnitRunner and AndroidX test dependencies.
 * This source compiles in CI after that wiring; only Local's real Find N2 TRACE
 * can establish device runtime acceptance.
 */
@RunWith(AndroidJUnit4::class)
class EmbeddingDeviceTraceTest {

    private companion object {
        const val TAG = "EmbeddingDeviceTrace"
        const val FALLBACK_MODEL_FILE_NAME = "embeddinggemma-2-text-270m.litertlm"
        const val L2_TOLERANCE = 1e-3
    }

    private lateinit var engine: EmbeddingEngine
    private lateinit var modelPath: String

    @Before
    fun setUp() {
        val args = InstrumentationRegistry.getArguments()
        val targetContext = InstrumentationRegistry.getInstrumentation().targetContext
        val appFilesDirectory = targetContext.getExternalFilesDir(null)
            ?: throw IllegalStateException("app external files directory is unavailable")
        val defaultModelPath = File(appFilesDirectory, FALLBACK_MODEL_FILE_NAME).absolutePath
        modelPath = args.getString("modelPath")?.takeIf { it.isNotBlank() } ?: defaultModelPath
        val modelFile = File(modelPath)
        assertTrue("model not found at $modelPath: adb push it first or pass -e modelPath <path>", modelFile.isFile)
        Log.i(TAG, "modelPath=$modelPath size=${modelFile.length()}")

        engine = EmbeddingEngine(EmbeddingEngineConfig(modelPath = modelPath, backend = Backend.CPU()))
        assertTrue("engine must not be initialized before initialize()", !engine.isInitialized())
        engine.initialize()
        assertTrue("engine must be initialized after initialize()", engine.isInitialized())
    }

    @After
    fun tearDown() {
        if (::engine.isInitialized && engine.isInitialized()) {
            engine.close()
        }
    }

    @Test
    fun singleInputProducesFiniteVector_recordsDimensionAndNorm() {
        val response = engine.computeEmbedding(
            listOf(InputData.Text("气血不足的饮食调理")),
            EmbeddingOptions()
        )
        assertFinite(response.embedding, "single")
        Log.i(TAG, "single: dimension=${response.embedding.size} l2norm=${
            norm(response.embedding)
        }")
    }

    @Test
    fun batchInputMatchesCardinalityAndSharesDimension() {
        val inputs = listOf(InputData.Text("甲"), InputData.Text("乙"), InputData.Text("丙"))
        val responses = engine.computeEmbeddingBatch(inputs.map { listOf(it) }, EmbeddingOptions())
        assertTrue("batch cardinality mismatch: expected 3 got ${responses.size}", responses.size == 3)
        val dimension = responses[0].embedding.size
        responses.forEach { r ->
            assertFinite(r.embedding, "batch")
            assertTrue("dimension not uniform across batch", r.embedding.size == dimension)
        }
        Log.i(TAG, "batch: count=${responses.size} dimension=$dimension")
    }

    @Test
    fun normalizedOutputHasUnitL2Norm() {
        val response = engine.computeEmbedding(
            listOf(InputData.Text("风寒感冒与风热感冒的区别")),
            EmbeddingOptions(normalize = true)
        )
        assertFinite(response.embedding, "normalized")
        val n = norm(response.embedding)
        assertTrue("normalize=true produced non-unit L2 norm $n", abs(n - 1.0) <= L2_TOLERANCE)
        Log.i(TAG, "normalized: dimension=${response.embedding.size} l2norm=$n")
    }

    @Test
    fun lifecycle_duplicateInitializeAndReleaseThenRecover() {
        val local = EmbeddingEngine(EmbeddingEngineConfig(modelPath = modelPath, backend = Backend.CPU()))
        try {
            local.initialize()
            assertThrowsIllegalState("re-initialize") { local.initialize() }

            local.close()
            assertThrowsIllegalState("compute after close") {
                local.computeEmbedding(listOf(InputData.Text("x")), EmbeddingOptions())
            }

            // Failure recovery: a fresh initialize() re-creates the native handle.
            local.initialize()
            val recovered = local.computeEmbedding(listOf(InputData.Text("recovered")), EmbeddingOptions())
            assertFinite(recovered.embedding, "recovered")
            Log.i(TAG, "lifecycle: double-init threw, compute-after-close threw, re-init+compute recovered (dim=${recovered.embedding.size})")
        } finally {
            if (local.isInitialized()) local.close()
        }
    }

    @Test
    fun computeBeforeInitializeThrows() {
        val local = EmbeddingEngine(EmbeddingEngineConfig(modelPath = modelPath, backend = Backend.CPU()))
        try {
            assertThrowsIllegalState("compute before initialize") {
                local.computeEmbedding(listOf(InputData.Text("x")), EmbeddingOptions())
            }
        } finally {
            if (local.isInitialized()) local.close()
        }
    }

    @Test
    fun observePeakMemoryAndTemperature_duringBatchOfTwenty() {
        val before = Debug.MemoryInfo()
        Debug.getMemoryInfo(before)

        val done = AtomicBoolean(false)
        val peakNativePssKb = AtomicInteger(0)
        val sampler = Thread {
            while (!done.get()) {
                val mi = Debug.MemoryInfo()
                Debug.getMemoryInfo(mi)
                peakNativePssKb.updateAndGet { current -> maxOf(current, mi.nativePss) }
                Thread.sleep(25)
            }
        }
        sampler.start()
        try {
            val inputs = (1..20).map { InputData.Text("重复样本 $it") }
            val responses = engine.computeEmbeddingBatch(inputs.map { listOf(it) }, EmbeddingOptions())
            assertTrue("batch of 20 mismatch: got ${responses.size}", responses.size == 20)
        } finally {
            done.set(true)
            sampler.join(1000)
        }

        val after = Debug.MemoryInfo()
        Debug.getMemoryInfo(after)

        Log.i(TAG, "memory: nativePssBefore=${before.nativePss}kB nativePssPeak=${peakNativePssKb.get()}kB nativePssAfter=${after.nativePss}kB")
        Log.i(TAG, "temperature: ${readThermalTemperature()}")
    }

    private fun assertFinite(vector: FloatArray, label: String) {
        assertTrue("$label: empty vector", vector.isNotEmpty())
        assertTrue("$label: non-finite value present", vector.all { it.isFinite() })
    }

    private fun norm(vector: FloatArray): Double =
        sqrt(vector.sumOf { it.toDouble() * it.toDouble() })

    private fun assertThrowsIllegalState(label: String, block: () -> Unit) {
        try {
            block()
        } catch (expected: IllegalStateException) {
            Log.i(TAG, "$label threw IllegalStateException as expected")
            return
        }
        fail("$label must throw IllegalStateException")
    }

    private fun readThermalTemperature(): String {
        val zones = File("/sys/class/thermal")
        if (!zones.exists() || !zones.isDirectory) return "unavailable"
        val temps = zones.listFiles()
            ?.filter { it.name.startsWith("thermal_zone") }
            ?.mapNotNull { zone ->
                runCatching {
                    File(zone, "temp").readText().trim().toLongOrNull()?.let { millideg ->
                        "${zone.name}=${millideg / 1000.0}C"
                    }
                }.getOrNull()
            }
            ?: emptyList()
        return if (temps.isEmpty()) "unavailable" else temps.joinToString(" ")
    }
}