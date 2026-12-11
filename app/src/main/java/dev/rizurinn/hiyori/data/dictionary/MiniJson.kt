package dev.rizurinn.hiyori.data.dictionary

/**
 * Minimal streaming-friendly JSON reader.
 *
 * The dictionary layer never loads a whole Yomichan bank into memory: files are read
 * line by line and each line parsed here. It also parses the `glossary_json` column,
 * which keeps the database layer free of `org.json` (and testable on a plain JVM).
 *
 * Values come back as [Map], [List], [String], [Double], [Boolean] or null.
 */
object MiniJson {

    fun parse(text: String): Any? {
        val reader = Cursor(text)
        reader.skipWhitespace()
        val value = reader.readValue()
        reader.skipWhitespace()
        return value
    }

    @Suppress("UNCHECKED_CAST")
    fun objectOrNull(text: String?): Map<String, Any?>? {
        if (text.isNullOrBlank()) return null
        return runCatching { parse(text) as? Map<String, Any?> }.getOrNull()
    }

    @Suppress("UNCHECKED_CAST")
    fun arrayOrNull(text: String?): List<Any?>? {
        if (text.isNullOrBlank()) return null
        return runCatching { parse(text) as? List<Any?> }.getOrNull()
    }

    private class Cursor(private val text: String) {
        private var index = 0

        fun skipWhitespace() {
            while (index < text.length && text[index].isWhitespace()) index++
        }

        fun readValue(): Any? {
            skipWhitespace()
            if (index >= text.length) throw IllegalArgumentException("Unexpected end of JSON")
            return when (val char = text[index]) {
                '{' -> readObject()
                '[' -> readArray()
                '"' -> readString()
                't' -> readLiteral("true", true)
                'f' -> readLiteral("false", false)
                'n' -> readLiteral("null", null)
                else -> if (char == '-' || char.isDigit()) readNumber() else
                    throw IllegalArgumentException("Unexpected '$char' at $index")
            }
        }

        private fun readLiteral(literal: String, value: Any?): Any? {
            require(text.startsWith(literal, index)) { "Bad literal at $index" }
            index += literal.length
            return value
        }

        private fun readObject(): Map<String, Any?> {
            index++ // {
            val result = LinkedHashMap<String, Any?>()
            skipWhitespace()
            if (index < text.length && text[index] == '}') {
                index++
                return result
            }
            while (true) {
                skipWhitespace()
                val key = readString()
                skipWhitespace()
                require(index < text.length && text[index] == ':') { "Expected ':' at $index" }
                index++
                result[key] = readValue()
                skipWhitespace()
                if (index >= text.length) throw IllegalArgumentException("Unterminated object")
                when (text[index]) {
                    ',' -> index++
                    '}' -> {
                        index++
                        return result
                    }
                    else -> throw IllegalArgumentException("Expected ',' or '}' at $index")
                }
            }
        }

        private fun readArray(): List<Any?> {
            index++ // [
            val result = ArrayList<Any?>()
            skipWhitespace()
            if (index < text.length && text[index] == ']') {
                index++
                return result
            }
            while (true) {
                result += readValue()
                skipWhitespace()
                if (index >= text.length) throw IllegalArgumentException("Unterminated array")
                when (text[index]) {
                    ',' -> index++
                    ']' -> {
                        index++
                        return result
                    }
                    else -> throw IllegalArgumentException("Expected ',' or ']' at $index")
                }
            }
        }

        private fun readString(): String {
            require(index < text.length && text[index] == '"') { "Expected string at $index" }
            index++
            val builder = StringBuilder()
            while (index < text.length) {
                when (val char = text[index++]) {
                    '"' -> return builder.toString()
                    '\\' -> {
                        val escape = text[index++]
                        when (escape) {
                            '"' -> builder.append('"')
                            '\\' -> builder.append('\\')
                            '/' -> builder.append('/')
                            'b' -> builder.append('\b')
                            'f' -> builder.append('\u000C')
                            'n' -> builder.append('\n')
                            'r' -> builder.append('\r')
                            't' -> builder.append('\t')
                            'u' -> {
                                builder.append(text.substring(index, index + 4).toInt(16).toChar())
                                index += 4
                            }
                            else -> throw IllegalArgumentException("Bad escape \\$escape")
                        }
                    }
                    else -> builder.append(char)
                }
            }
            throw IllegalArgumentException("Unterminated string")
        }

        private fun readNumber(): Double {
            val start = index
            if (index < text.length && text[index] == '-') index++
            while (index < text.length &&
                (text[index].isDigit() || text[index] == '.' || text[index] == 'e' ||
                    text[index] == 'E' || text[index] == '+' || text[index] == '-')
            ) {
                index++
            }
            return text.substring(start, index).toDouble()
        }
    }
}
