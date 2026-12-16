package com.nihaisha.nihaisha_app

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.security.MessageDigest

/**
 * Resumes the fixed, immutable App-managed model download into app-private
 * staging storage. The importer remains responsible for model-container and
 * metadata verification and the final atomic installation.
 */
internal object LocalEmbeddingResumableDownloader {
    fun download(
        destination: File,
        expectedByteLength: Long,
        expectedSha256: String,
        openConnection: () -> HttpURLConnection,
        configureConnection: (HttpURLConnection, Long) -> Unit = { _, _ -> }
    ): File {
        require(expectedByteLength > 0L) { "AI_LOCAL_EMBEDDING_DOWNLOAD_LENGTH_INVALID" }
        require(Regex("^[a-fA-F0-9]{64}$").matches(expectedSha256)) {
            "AI_LOCAL_EMBEDDING_DOWNLOAD_HASH_INVALID"
        }
        val parent = destination.parentFile
            ?: throw IOException("AI_LOCAL_EMBEDDING_DOWNLOAD_DIRECTORY_INVALID")
        if (!parent.exists() && !parent.mkdirs()) {
            throw IOException("AI_LOCAL_EMBEDDING_DOWNLOAD_DIRECTORY_UNAVAILABLE")
        }
        require(destination.isFile || !destination.exists()) {
            "AI_LOCAL_EMBEDDING_DOWNLOAD_STAGING_PATH_INVALID"
        }

        var offset = if (destination.isFile) destination.length() else 0L
        if (offset > expectedByteLength) {
            destination.delete()
            offset = 0L
        }
        if (offset == expectedByteLength) {
            verifyCompleteFile(destination, expectedByteLength, expectedSha256)
            return destination
        }

        val connection = openConnection()
        try {
            configureConnection(connection, offset)
            connection.connect()
            val status = connection.responseCode
            if (status == HttpURLConnection.HTTP_REQUESTED_RANGE_NOT_SATISFIABLE &&
                offset == expectedByteLength
            ) {
                verifyCompleteFile(destination, expectedByteLength, expectedSha256)
                return destination
            }

            val append = when (status) {
                HttpURLConnection.HTTP_OK -> false
                HttpURLConnection.HTTP_PARTIAL -> {
                    val range = parseContentRange(connection.getHeaderField("Content-Range"))
                    require(range.first == offset && range.second == expectedByteLength - 1L &&
                        range.third == expectedByteLength
                    ) { "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISMATCH" }
                    true
                }
                else -> throw IOException("AI_LOCAL_EMBEDDING_DOWNLOAD_HTTP_ERROR")
            }
            if (offset > 0L && status == HttpURLConnection.HTTP_OK) {
                // Some mirrors ignore Range. Restart from byte zero rather than
                // appending a full response to a partial file.
                offset = 0L
            }
            if (status == HttpURLConnection.HTTP_PARTIAL && offset == 0L) {
                require(parseContentRange(connection.getHeaderField("Content-Range")).first == 0L) {
                    "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISMATCH"
                }
            }

            connection.inputStream.use { input ->
                FileOutputStream(destination, append).use { output ->
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        if (read == 0) continue
                        val nextLength = destination.length() + read.toLong()
                        require(nextLength <= expectedByteLength) {
                            "AI_LOCAL_EMBEDDING_DOWNLOAD_LENGTH_EXCEEDED"
                        }
                        output.write(buffer, 0, read)
                    }
                    output.fd.sync()
                }
            }
        } finally {
            connection.disconnect()
        }

        verifyCompleteFile(destination, expectedByteLength, expectedSha256)
        return destination
    }

    private fun parseContentRange(value: String?): Triple<Long, Long, Long> {
        val match = value?.let {
            Regex("^bytes (\\d+)-(\\d+)/(\\d+)$").matchEntire(it.trim())
        } ?: throw IOException("AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_MISSING")
        val start = match.groupValues[1].toLong()
        val end = match.groupValues[2].toLong()
        val total = match.groupValues[3].toLong()
        require(start >= 0L && end >= start && total > end) {
            "AI_LOCAL_EMBEDDING_DOWNLOAD_CONTENT_RANGE_INVALID"
        }
        return Triple(start, end, total)
    }

    private fun verifyCompleteFile(file: File, expectedLength: Long, expectedSha256: String) {
        require(file.isFile && file.length() == expectedLength) {
            "AI_LOCAL_EMBEDDING_DOWNLOAD_LENGTH_MISMATCH"
        }
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(1024 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                if (read == 0) continue
                digest.update(buffer, 0, read)
            }
        }
        val actual = digest.digest().joinToString("") { byte ->
            "%02x".format(byte.toInt() and 0xff)
        }
        if (!actual.equals(expectedSha256, ignoreCase = true)) {
            file.delete()
            throw IllegalArgumentException("AI_LOCAL_EMBEDDING_DOWNLOAD_HASH_MISMATCH")
        }
    }
}
