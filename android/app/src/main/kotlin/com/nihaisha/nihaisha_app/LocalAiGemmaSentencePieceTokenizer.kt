package com.nihaisha.nihaisha_app

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.PriorityQueue
import java.util.zip.GZIPInputStream

/**
 * Exact token counting for the fixed Gemma 4 E4B SentencePiece vocabulary.
 *
 * LiteRT-LM 0.18.0/0.20.1 does not expose a tokenize API. The bundled
 * SentencePiece model (Gemma BPE, 262144 pieces, identity normalizer, byte
 * fallback) is parsed and run directly so the 4096-token input budget is based
 * on actual tokenizer output, never a character ratio.
 *
 * The model file is pinned by byte length and SHA-256; any mismatch, unsupported
 * vocabulary shape or parser error fails closed with
 * AI_INPUT_BUDGET_TOKENIZER_UNAVAILABLE.
 */
internal interface LocalAiTokenCounter {
    fun countTokens(text: String): Int
}

internal class LocalAiTokenCounterUnavailableException(
    message: String
) : IllegalStateException(message)

internal class LocalAiGemmaSentencePieceTokenizer private constructor(
    private val scores: HashMap<String, Float>,
    private val bytePieces: Array<String?>
) : LocalAiTokenCounter {

    override fun countTokens(text: String): Int {
        if (text.isEmpty()) return 0
        val normalized = normalize(text)
        val symbols = ArrayList<String>(normalized.length)
        var index = 0
        while (index < normalized.length) {
            val codePoint = normalized.codePointAt(index)
            val character = String(Character.toChars(codePoint))
            if (scores.containsKey(character)) {
                symbols.add(character)
            } else {
                val bytes = character.toByteArray(Charsets.UTF_8)
                for (byte in bytes) {
                    val piece = bytePieces[byte.toInt() and 0xff]
                        ?: throw LocalAiTokenCounterUnavailableException(
                            "AI_INPUT_BUDGET_TOKENIZER_BYTE_TOKEN_MISSING"
                        )
                    symbols.add(piece)
                }
            }
            index += Character.charCount(codePoint)
        }
        return mergeCount(symbols)
    }

    private fun normalize(text: String): String {
        // Validated at load time: Gemma SentencePiece uses the identity
        // normalizer with only whitespace escaping enabled.
        return text.replace(' ', '\u2581')
    }

    private fun mergeCount(initial: List<String>): Int {
        val count = initial.size
        if (count <= 1) return count
        val symbols = arrayOfNulls<String>(count)
        val left = IntArray(count) { it - 1 }
        val right = IntArray(count) { if (it + 1 < count) it + 1 else -1 }
        val alive = BooleanArray(count) { true }
        val version = IntArray(count)
        for (i in 0 until count) symbols[i] = initial[i]

        val queue = PriorityQueue<MergeCandidate>(CANDIDATE_COMPARATOR)
        for (i in 0 until count - 1) {
            pushCandidate(queue, symbols, i, i + 1, version)
        }

        var aliveCount = count
        while (queue.isNotEmpty()) {
            val candidate = queue.poll()
            val leftIndex = candidate.leftIndex
            val rightIndex = candidate.rightIndex
            if (leftIndex < 0 || rightIndex < 0) continue
            if (!alive[leftIndex] || !alive[rightIndex]) continue
            if (right[leftIndex] != rightIndex) continue
            if (version[leftIndex] != candidate.leftVersion ||
                version[rightIndex] != candidate.rightVersion
            ) {
                continue
            }
            val leftSymbol = symbols[leftIndex] ?: continue
            val rightSymbol = symbols[rightIndex] ?: continue
            val merged = leftSymbol + rightSymbol
            val mergedScore = scores[merged] ?: continue
            if (mergedScore != candidate.score) continue

            val nextAfterRight = right[rightIndex]
            symbols[leftIndex] = merged
            alive[rightIndex] = false
            aliveCount -= 1
            right[leftIndex] = nextAfterRight
            if (nextAfterRight != -1) left[nextAfterRight] = leftIndex
            version[leftIndex] += 1
            version[rightIndex] += 1

            val previous = left[leftIndex]
            if (previous != -1) {
                pushCandidate(queue, symbols, previous, leftIndex, version)
            }
            val next = right[leftIndex]
            if (next != -1) {
                pushCandidate(queue, symbols, leftIndex, next, version)
            }
        }
        return aliveCount
    }

    private fun pushCandidate(
        queue: PriorityQueue<MergeCandidate>,
        symbols: Array<String?>,
        leftIndex: Int,
        rightIndex: Int,
        version: IntArray
    ) {
        val leftSymbol = symbols[leftIndex] ?: return
        val rightSymbol = symbols[rightIndex] ?: return
        val score = scores[leftSymbol + rightSymbol] ?: return
        queue.add(
            MergeCandidate(
                score = score,
                leftIndex = leftIndex,
                rightIndex = rightIndex,
                leftVersion = version[leftIndex],
                rightVersion = version[rightIndex]
            )
        )
    }

    private data class MergeCandidate(
        val score: Float,
        val leftIndex: Int,
        val rightIndex: Int,
        val leftVersion: Int,
        val rightVersion: Int
    )

    companion object {
        const val tokenizerId = "gemma_sentencepiece_262144"
        const val tokenizerRevision =
            "tokenizer-sha256-e594c8a90eb08d8bda498ff4747977dc827ae0c3c56b5c0d41a605a22d02ef03"
        const val modelSha256 =
            "e594c8a90eb08d8bda498ff4747977dc827ae0c3c56b5c0d41a605a22d02ef03"
        const val modelByteLength = 4_689_013
        const val vocabularySize = 262_144
        const val assetPath =
            "flutter_assets/test/fixtures/embeddinggemma2-tokenizer.model.gz"

        private const val PIECE_TYPE_NORMAL = 1
        private const val PIECE_TYPE_BYTE = 6
        private const val MODEL_TYPE_BPE = 2
        private val CANDIDATE_COMPARATOR =
            Comparator<MergeCandidate> { first, second ->
                val byScore = second.score.compareTo(first.score)
                if (byScore != 0) byScore else first.leftIndex.compareTo(second.leftIndex)
            }

        fun fromGzipBytes(gzipBytes: ByteArray): LocalAiGemmaSentencePieceTokenizer {
            val raw = try {
                GZIPInputStream(ByteArrayInputStream(gzipBytes)).use { input ->
                    val output = ByteArrayOutputStream(modelByteLength)
                    val buffer = ByteArray(16 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                    }
                    output.toByteArray()
                }
            } catch (error: Exception) {
                throw LocalAiTokenCounterUnavailableException(
                    "AI_INPUT_BUDGET_TOKENIZER_GZIP_FAILED:${error.javaClass.simpleName}"
                )
            }
            return fromModelBytes(raw)
        }

        fun fromModelBytes(bytes: ByteArray): LocalAiGemmaSentencePieceTokenizer {
            if (bytes.size != modelByteLength) {
                throw LocalAiTokenCounterUnavailableException(
                    "AI_INPUT_BUDGET_TOKENIZER_SIZE_MISMATCH"
                )
            }
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(bytes)
                .joinToString("") { byte -> "%02x".format(byte.toInt() and 0xff) }
            if (digest != modelSha256) {
                throw LocalAiTokenCounterUnavailableException(
                    "AI_INPUT_BUDGET_TOKENIZER_CHECKSUM_MISMATCH"
                )
            }

            val scores = HashMap<String, Float>(vocabularySize * 2)
            val bytePieces = arrayOfNulls<String>(256)
            var pieceCount = 0
            var modelType = 1
            var vocabSize = 0
            var byteFallback = false
            var unkId = 0
            var bosId = 1
            var eosId = 2
            var padId = -1
            var unkPiece = "<unk>"
            var normalizerName = ""
            var precompiledCharsmap = ByteArray(0)
            var addDummyPrefix = true
            var removeExtraWhitespaces = true
            var escapeWhitespaces = true

            val reader = ProtoReader(bytes)
            while (reader.hasMore()) {
                val tag = reader.readTag() ?: break
                when (tag.fieldNumber) {
                    1 -> {
                        if (tag.wireType != WIRE_LENGTH_DELIMITED) {
                            reader.skip(tag.wireType)
                            continue
                        }
                        val pieceReader = reader.readEmbedded()
                        var piece = ""
                        var score = 0.0f
                        var type = PIECE_TYPE_NORMAL
                        while (pieceReader.hasMore()) {
                            val pieceTag = pieceReader.readTag() ?: break
                            when (pieceTag.fieldNumber) {
                                1 -> if (pieceTag.wireType == WIRE_LENGTH_DELIMITED) {
                                    piece = pieceReader.readString()
                                } else pieceReader.skip(pieceTag.wireType)
                                2 -> if (pieceTag.wireType == WIRE_FIXED32) {
                                    score = pieceReader.readFloat()
                                } else pieceReader.skip(pieceTag.wireType)
                                3 -> if (pieceTag.wireType == WIRE_VARINT) {
                                    type = pieceReader.readVarint().toInt()
                                } else pieceReader.skip(pieceTag.wireType)
                                else -> pieceReader.skip(pieceTag.wireType)
                            }
                        }
                        scores[piece] = score
                        if (type == PIECE_TYPE_BYTE) {
                            extractByteValue(piece)?.let { byteValue ->
                                bytePieces[byteValue] = piece
                            }
                        }
                        pieceCount += 1
                    }
                    2 -> {
                        if (tag.wireType != WIRE_LENGTH_DELIMITED) {
                            reader.skip(tag.wireType)
                            continue
                        }
                        val specReader = reader.readEmbedded()
                        while (specReader.hasMore()) {
                            val specTag = specReader.readTag() ?: break
                            when (specTag.fieldNumber) {
                                3 -> if (specTag.wireType == WIRE_VARINT) {
                                    modelType = specReader.readVarint().toInt()
                                } else specReader.skip(specTag.wireType)
                                4 -> if (specTag.wireType == WIRE_VARINT) {
                                    vocabSize = specReader.readVarint().toInt()
                                } else specReader.skip(specTag.wireType)
                                35 -> if (specTag.wireType == WIRE_VARINT) {
                                    byteFallback = specReader.readVarint() != 0L
                                } else specReader.skip(specTag.wireType)
                                40 -> if (specTag.wireType == WIRE_VARINT) {
                                    unkId = specReader.readVarint().toInt()
                                } else specReader.skip(specTag.wireType)
                                41 -> if (specTag.wireType == WIRE_VARINT) {
                                    bosId = specReader.readVarint().toInt()
                                } else specReader.skip(specTag.wireType)
                                42 -> if (specTag.wireType == WIRE_VARINT) {
                                    eosId = specReader.readVarint().toInt()
                                } else specReader.skip(specTag.wireType)
                                43 -> if (specTag.wireType == WIRE_VARINT) {
                                    padId = specReader.readVarint().toInt()
                                } else specReader.skip(specTag.wireType)
                                45 -> if (specTag.wireType == WIRE_LENGTH_DELIMITED) {
                                    unkPiece = specReader.readString()
                                } else specReader.skip(specTag.wireType)
                                else -> specReader.skip(specTag.wireType)
                            }
                        }
                    }
                    3 -> {
                        if (tag.wireType != WIRE_LENGTH_DELIMITED) {
                            reader.skip(tag.wireType)
                            continue
                        }
                        val specReader = reader.readEmbedded()
                        while (specReader.hasMore()) {
                            val specTag = specReader.readTag() ?: break
                            when (specTag.fieldNumber) {
                                1 -> if (specTag.wireType == WIRE_LENGTH_DELIMITED) {
                                    normalizerName = specReader.readString()
                                } else specReader.skip(specTag.wireType)
                                2 -> if (specTag.wireType == WIRE_LENGTH_DELIMITED) {
                                    precompiledCharsmap = specReader.readBytes()
                                } else specReader.skip(specTag.wireType)
                                3 -> if (specTag.wireType == WIRE_VARINT) {
                                    addDummyPrefix = specReader.readVarint() != 0L
                                } else specReader.skip(specTag.wireType)
                                4 -> if (specTag.wireType == WIRE_VARINT) {
                                    removeExtraWhitespaces = specReader.readVarint() != 0L
                                } else specReader.skip(specTag.wireType)
                                5 -> if (specTag.wireType == WIRE_VARINT) {
                                    escapeWhitespaces = specReader.readVarint() != 0L
                                } else specReader.skip(specTag.wireType)
                                else -> specReader.skip(specTag.wireType)
                            }
                        }
                    }
                    else -> reader.skip(tag.wireType)
                }
            }

            if (modelType != MODEL_TYPE_BPE ||
                vocabSize != vocabularySize ||
                pieceCount != vocabularySize ||
                !byteFallback ||
                unkId != 3 ||
                bosId != 2 ||
                eosId != 1 ||
                padId != 0 ||
                bytePieces.any { it == null } ||
                normalizerName != "identity" ||
                precompiledCharsmap.isNotEmpty() ||
                addDummyPrefix ||
                removeExtraWhitespaces ||
                !escapeWhitespaces
            ) {
                throw LocalAiTokenCounterUnavailableException(
                    "AI_INPUT_BUDGET_TOKENIZER_MODEL_INVALID"
                )
            }
            return LocalAiGemmaSentencePieceTokenizer(
                scores = scores,
                bytePieces = bytePieces
            )
        }

        private fun extractByteValue(piece: String): Int? {
            if (piece.length != 6) return null
            if (!piece.startsWith("<0x") || !piece.endsWith(">")) return null
            return piece.substring(3, 5).toIntOrNull(16)
        }
    }
}

private const val WIRE_VARINT = 0
private const val WIRE_FIXED64 = 1
private const val WIRE_LENGTH_DELIMITED = 2
private const val WIRE_FIXED32 = 5

private data class ProtoTag(val fieldNumber: Int, val wireType: Int)

private class ProtoReader(
    private val data: ByteArray,
    private var position: Int = 0,
    private val end: Int = data.size
) {
    fun hasMore(): Boolean = position < end

    fun readVarint(): Long {
        var result = 0L
        var shift = 0
        while (shift < 64) {
            if (position >= end) throw LocalAiTokenCounterUnavailableException(
                "AI_INPUT_BUDGET_TOKENIZER_PROTO_TRUNCATED"
            )
            val byte = data[position++].toInt() and 0xff
            result = result or ((byte and 0x7f).toLong() shl shift)
            if ((byte and 0x80) == 0) return result
            shift += 7
        }
        throw LocalAiTokenCounterUnavailableException(
            "AI_INPUT_BUDGET_TOKENIZER_PROTO_VARINT_OVERFLOW"
        )
    }

    fun readTag(): ProtoTag? {
        if (!hasMore()) return null
        val raw = readVarint()
        if (raw == 0L) return null
        return ProtoTag((raw ushr 3).toInt(), (raw and 0x7).toInt())
    }

    fun readEmbedded(): ProtoReader {
        val length = lengthDelimitedLength()
        val start = position
        position += length
        return ProtoReader(data, start, start + length)
    }

    fun readString(): String {
        val length = lengthDelimitedLength()
        val value = String(data, position, length, Charsets.UTF_8)
        position += length
        return value
    }

    fun readBytes(): ByteArray {
        val length = lengthDelimitedLength()
        val value = data.copyOfRange(position, position + length)
        position += length
        return value
    }

    fun readFloat(): Float {
        if (position + 4 > end) {
            throw LocalAiTokenCounterUnavailableException(
                "AI_INPUT_BUDGET_TOKENIZER_PROTO_TRUNCATED"
            )
        }
        val value = ByteBuffer.wrap(data, position, 4)
            .order(ByteOrder.LITTLE_ENDIAN)
            .float
        position += 4
        return value
    }

    fun skip(wireType: Int) {
        when (wireType) {
            WIRE_VARINT -> readVarint()
            WIRE_FIXED64 -> advance(8)
            WIRE_LENGTH_DELIMITED -> advance(lengthDelimitedLength())
            WIRE_FIXED32 -> advance(4)
            else -> throw LocalAiTokenCounterUnavailableException(
                "AI_INPUT_BUDGET_TOKENIZER_PROTO_UNSUPPORTED_WIRE_TYPE:$wireType"
            )
        }
    }

    private fun lengthDelimitedLength(): Int {
        val length = readVarint()
        if (length < 0L || length > Int.MAX_VALUE) {
            throw LocalAiTokenCounterUnavailableException(
                "AI_INPUT_BUDGET_TOKENIZER_PROTO_LENGTH_INVALID"
            )
        }
        val intLength = length.toInt()
        if (position + intLength > end) {
            throw LocalAiTokenCounterUnavailableException(
                "AI_INPUT_BUDGET_TOKENIZER_PROTO_TRUNCATED"
            )
        }
        return intLength
    }

    private fun advance(count: Int) {
        if (count < 0 || position + count > end) {
            throw LocalAiTokenCounterUnavailableException(
                "AI_INPUT_BUDGET_TOKENIZER_PROTO_TRUNCATED"
            )
        }
        position += count
    }
}
