package com.nihaisha.nihaisha_app

import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
            lateinit var connection: FakeConnection
            val result = LocalEmbeddingResumableDownloader.download(
                destination = partial,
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
            assertEquals("bytes=4-", connection.requestedRange)
            assertEquals(bytes.size, result.length().toInt())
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

    @Test
    fun acceptsPartialResponseFromZeroWhenServerHonorsRange() {
        val dir = directory()
        try {
            val target = File(dir, "model.download")
            val result = LocalEmbeddingResumableDownloader.download(
                destination = target,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_PARTIAL,
                        bytes,
                        mapOf("Content-Range" to "bytes 0-9/10")
                    )
                }
            )
            assertArrayEquals(bytes, result.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsPartialResponseWithoutContentRangeAndPreservesPrefix() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            val prefix = bytes.copyOfRange(0, 4)
            partial.writeBytes(prefix)
            val error = assertThrows(IOException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_PARTIAL,
                            bytes.copyOfRange(4, bytes.size)
                        )
                    }
                )
            }
            assertEquals("AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISSING", error.message)
            assertArrayEquals(prefix, partial.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsContentRangeWithWrongTotalLengthAndPreservesPrefix() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            val prefix = bytes.copyOfRange(0, 4)
            partial.writeBytes(prefix)
            val error = assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_PARTIAL,
                            bytes.copyOfRange(4, bytes.size),
                            mapOf("Content-Range" to "bytes 4-9/11")
                        )
                    }
                )
            }
            assertEquals(
                "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISMATCH",
                error.message
            )
            assertArrayEquals(prefix, partial.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsContentRangeWithWrongStartWrongEndOrInvalidBoundsAndPreservesPrefix() {
        val invalidRanges = listOf(
            "bytes 5-9/10" to "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISMATCH",
            "bytes 4-8/10" to "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISMATCH",
            "bytes 0-9/10" to "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISMATCH",
            "bytes 9-4/10" to "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_INVALID",
            "bytes 4-9/9" to "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_INVALID"
        )
        invalidRanges.forEach { (contentRange, expectedCode) ->
            val dir = directory()
            try {
                val partial = File(dir, "model.download")
                val prefix = bytes.copyOfRange(0, 4)
                partial.writeBytes(prefix)
                val error = assertThrows(IllegalArgumentException::class.java) {
                    LocalEmbeddingResumableDownloader.download(
                        destination = partial,
                        expectedByteLength = bytes.size.toLong(),
                        expectedSha256 = sha256(bytes),
                        openConnection = {
                            FakeConnection(
                                URL("https://example.invalid/model"),
                                HttpURLConnection.HTTP_PARTIAL,
                                bytes.copyOfRange(4, bytes.size),
                                mapOf("Content-Range" to contentRange)
                            )
                        }
                    )
                }
                assertEquals(contentRange, expectedCode, error.message)
                assertArrayEquals(contentRange, prefix, partial.readBytes())
            } finally {
                dir.deleteRecursively()
            }
        }
    }

    @Test
    fun rejectsMalformedOrMissingContentRangeAndPreservesPrefix() {
        listOf("bytes 4-9", "bytes */10", "").forEach { contentRange ->
            val dir = directory()
            try {
                val partial = File(dir, "model.download")
                val prefix = bytes.copyOfRange(0, 4)
                partial.writeBytes(prefix)
                val error = assertThrows(IOException::class.java) {
                    LocalEmbeddingResumableDownloader.download(
                        destination = partial,
                        expectedByteLength = bytes.size.toLong(),
                        expectedSha256 = sha256(bytes),
                        openConnection = {
                            FakeConnection(
                                URL("https://example.invalid/model"),
                                HttpURLConnection.HTTP_PARTIAL,
                                bytes.copyOfRange(4, bytes.size),
                                mapOf("Content-Range" to contentRange)
                            )
                        }
                    )
                }
                assertEquals(contentRange, "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISSING", error.message)
                assertArrayEquals(contentRange, prefix, partial.readBytes())
            } finally {
                dir.deleteRecursively()
            }
        }
    }

    @Test
    fun partial206ResponseEndingEarlyKeepsBytesForNextResume() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            partial.writeBytes(bytes.copyOfRange(0, 4))
            val lengthError = assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_PARTIAL,
                            bytes.copyOfRange(4, 7),
                            mapOf("Content-Range" to "bytes 4-9/10")
                        )
                    }
                )
            }
            assertEquals("AI_LOCAL_EMBEDDING_DOWNLOAD_LENGTH_MISMATCH", lengthError.message)
            assertArrayEquals(bytes.copyOfRange(0, 7), partial.readBytes())

            lateinit var connection: FakeConnection
            val result = LocalEmbeddingResumableDownloader.download(
                destination = partial,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_PARTIAL,
                        bytes.copyOfRange(7, bytes.size),
                        mapOf("Content-Range" to "bytes 7-9/10")
                    ).also { connection = it }
                },
                configureConnection = { remote, offset ->
                    if (offset > 0L) remote.setRequestProperty("Range", "bytes=$offset-")
                }
            )
            assertEquals("bytes=7-", connection.requestedRange)
            assertArrayEquals(bytes, result.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsEmptyZeroByteResponseWithoutAcceptingItAsComplete() {
        val dir = directory()
        try {
            val target = File(dir, "model.download")
            val error = assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = target,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_OK,
                            ByteArray(0)
                        )
                    }
                )
            }
            assertEquals("AI_LOCAL_EMBEDDING_DOWNLOAD_LENGTH_MISMATCH", error.message)
            assertEquals(0L, target.length())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun connectionDropDuringRangeIgnoredRestartKeepsOnlyTheNewPrefixForResume() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            partial.writeBytes(bytes.copyOfRange(0, 4))
            assertThrows(IOException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        object : HttpURLConnection(URL("https://example.invalid/model")) {
                            override fun connect() = Unit
                            override fun disconnect() = Unit
                            override fun usingProxy(): Boolean = false
                            override fun getResponseCode() = HTTP_OK
                            override fun getInputStream() = object : java.io.InputStream() {
                                private var index = 0
                                override fun read(): Int {
                                    if (index < 2) return bytes[index++].toInt()
                                    throw IOException("connection dropped after restart")
                                }
                            }
                        }
                    }
                )
            }
            assertArrayEquals(bytes.copyOfRange(0, 2), partial.readBytes())

            lateinit var connection: FakeConnection
            val result = LocalEmbeddingResumableDownloader.download(
                destination = partial,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_PARTIAL,
                        bytes.copyOfRange(2, bytes.size),
                        mapOf("Content-Range" to "bytes 2-9/10")
                    ).also { connection = it }
                },
                configureConnection = { remote, offset ->
                    if (offset > 0L) remote.setRequestProperty("Range", "bytes=$offset-")
                }
            )
            assertEquals("bytes=2-", connection.requestedRange)
            assertArrayEquals(bytes, result.readBytes())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsOversizedResponseWithoutWritingPastExpectedLength() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            partial.writeBytes(bytes.copyOfRange(0, 4))
            val oversized = bytes + byteArrayOf(99)
            val error = assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_OK,
                            oversized
                        )
                    }
                )
            }
            assertEquals("AI_LOCAL_EMBEDDING_DOWNLOAD_LENGTH_EXCEEDED", error.message)
            assertTrue(partial.length() <= bytes.size.toLong())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun rejectsResumedDownloadWithWrongDigestAndDeletesStaging() {
        val dir = directory()
        try {
            val partial = File(dir, "model.download")
            partial.writeBytes(bytes.copyOfRange(0, 4))
            val corruptedTail = bytes.copyOfRange(4, bytes.size).also {
                it[it.size - 1] = (it[it.size - 1] + 1).toByte()
            }
            val error = assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingResumableDownloader.download(
                    destination = partial,
                    expectedByteLength = bytes.size.toLong(),
                    expectedSha256 = sha256(bytes),
                    openConnection = {
                        FakeConnection(
                            URL("https://example.invalid/model"),
                            HttpURLConnection.HTTP_PARTIAL,
                            corruptedTail,
                            mapOf("Content-Range" to "bytes 4-9/10")
                        )
                    }
                )
            }
            assertEquals("AI_LOCAL_EMBEDDING_DOWNLOAD_HASH_MISMATCH", error.message)
            assertFalse(partial.exists())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun verifiedResumedDownloadInstallsAtomicallyAndRemovesStaging() {
        val dir = directory()
        try {
            val staging = File(dir, "model.download")
            val target = File(dir, "embedding.litertlm")
            val installing = File(dir, "embedding.litertlm.importing")
            val previous = File(dir, "embedding.litertlm.previous")
            staging.writeBytes(bytes.copyOfRange(0, 4))

            val downloaded = LocalEmbeddingResumableDownloader.download(
                destination = staging,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                openConnection = {
                    FakeConnection(
                        URL("https://example.invalid/model"),
                        HttpURLConnection.HTTP_PARTIAL,
                        bytes.copyOfRange(4, bytes.size),
                        mapOf("Content-Range" to "bytes 4-9/10")
                    )
                }
            )
            val verified = LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                source = downloaded.inputStream(),
                temporaryFile = installing,
                expectedByteLength = bytes.size.toLong(),
                expectedSha256 = sha256(bytes),
                expectedMagic = bytes.copyOfRange(0, 4)
            )
            LocalEmbeddingModelImportFilePolicy.replaceAtomically(installing, target)
            assertTrue(staging.delete())

            assertEquals(bytes.size.toLong(), verified.byteLength)
            assertArrayEquals(bytes, target.readBytes())
            assertFalse(staging.exists())
            assertFalse(installing.exists())
            assertFalse(previous.exists())
        } finally {
            dir.deleteRecursively()
        }
    }
}
