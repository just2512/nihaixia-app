package com.nihaisha.nihaisha_app

import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalEmbeddingResumableDownloaderTest {
    private val bytes = "0123456789".toByteArray()

    private fun sha256(value: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(value)
            .joinToString("") { "%02x".format(it.toInt() and 0xff) }

    private fun directory(): File =
        kotlin.io.path.createTempDirectory("embedding-download-").toFile()

    private class FakeConnection(
        url: URL,
        private val status: Int,
        private val body: ByteArray,
        private val headers: Map<String, String> = emptyMap()
    ) : HttpURLConnection(url) {
        var requestedRange: String? = null
            private set

        override fun connect() = Unit
        override fun disconnect() = Unit
        override fun usingProxy(): Boolean = false
        override fun getResponseCode(): Int = status
        override fun getHeaderField(name: String): String? =
            headers.entries.firstOrNull { it.key.equals(name, ignoreCase = true) }?.value
        override fun getInputStream() = ByteArrayInputStream(body)
        override fun setRequestProperty(key: String, value: String) {
            if (key.equals("Range", ignoreCase = true)) requestedRange = value
            super.setRequestProperty(key, value)
        }
    }

    @Test
    fun downloadsFromZeroWhenNoStagingFileExists() {
        val dir = directory()
        try {
            val target = File(dir, "model.download")
            lateinit var connection: FakeConnection
            val result = LocalEmbeddingResumableDownloader.download(
                destination = target,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_OK,
                        bytes
                    ).also { connection = it }
                },
                configureConnection = { remote, offset ->
                    if (offset > 0L) remote.setRequestProperty("Range", "bytes=$offset-")
                }
            )
            assertEquals(null, connection.requestedRange)
            assertArrayEquals(bytes, result.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun resumesFromPersistedPartialBytesAndValidatesContentRange() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            partial.writeBytes(bytes.copyOfRange(0, 4))
            lateinit var connection: FakeConnection
            val result = LocalEmbeddingResumableDownloader.download(
                destination = partial,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_PARTIAL,
                        bytes.copyOfRange(4, bytes.size),
                        mapOf("Content-Range" to "bytes 4-9/10")
                    ).also { connection = it }
                },
                configureConnection = { remote, offset ->
                    if (offset > 0L) remote.setRequestProperty("Range", "bytes=$offset-")
                }
            )
            assertEquals("bytes=4-", connection.requestedRange)
            assertArrayEquals(bytes, result.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun restartsWhenServerIgnoresRangeInsteadOfAppendingDuplicateBytes() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            partial.writeBytes(bytes.copyOfRange(0, 4))
            val result = LocalEmbeddingResumableDownloader.download(
                destination = partial,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_OK,
                        bytes
                    )
                },
                configureConnection = { remote, offset ->
                    if (offset > 0L) remote.setRequestProperty("Range", "bytes=$offset-")
                }
            )
            assertArrayEquals(bytes, result.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsMismatchedContentRangeAndKeepsVerifiedPrefixForRetry() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            val prefix = bytes.copyOfRange(0, 4)
            partial.writeBytes(prefix)
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_PARTIAL,
                            bytes.copyOfRange(4, bytes.size),
                            mapOf("Content-Range" to "bytes 3-9/10")
                        )
                    }
                )
            }
            assertArrayEquals(prefix, partial.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun preservesReceivedBytesWhenConnectionDropsAndResumesNextTime() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            assertThrows(IOException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        object : HttpURLConnection(URL("https://example.invalid/model")) {
                            override fun connect() = Unit
                            override fun disconnect() = Unit
                            override fun usingProxy() = false
                            override fun getResponseCode() = HTTP_OK
                            override fun getInputStream() = object : java.io.InputStream() {
                                private var sent = false
                                override fun read(): Int {
                                    if (!sent) {
                                        sent = true
                                        return bytes[0].toInt()
                                    }
                                    throw IOException("connection dropped")
                                }
                            }
                        }
                    }
                )
            }
            assertEquals(1L, partial.length())
            val result = LocalEmbeddingResumableDownloader.download(
                destination = partial,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_PARTIAL,
                        bytes.copyOfRange(1, bytes.size),
                        mapOf("Content-Range" to "bytes 1-9/10")
                    )
                }
            )
            assertArrayEquals(bytes, result.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsCompletedDownloadWithWrongDigestAndDeletesIt() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = "0".repeat(64),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_OK,
                            bytes
                        )
                    }
                )
            }
            assertTrue(!partial.exists())
        } finally {
            dir.deleteRecursively()
        }
    }
}
