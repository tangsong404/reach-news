package com.tangsong404.reachnews.domain

// MARK: - 日报正文

data class BriefBody(
    val paragraphs: List<BriefParagraph>
) {
    val isEmpty: Boolean
        get() = paragraphs.all { paragraph ->
            paragraph.segments.all { it.displayText.trim().isEmpty() }
        }

    fun toMarkdown(): String {
        return paragraphs.joinToString("\n\n") { paragraph ->
            paragraph.segments.joinToString("") { segment ->
                when (segment) {
                    is BriefSegment.Text -> segment.text
                    is BriefSegment.Link -> {
                        val label = segment.text.replace("]", "\\]")
                        "[$label](${segment.url})"
                    }
                }
            }
        }
    }
}

data class BriefParagraph(
    val segments: List<BriefSegment>
) {
    val id: String
        get() = segments.joinToString("|") { it.identity }
}

sealed class BriefSegment {
    data class Text(val text: String) : BriefSegment()
    data class Link(val text: String, val url: String, override val itemID: String?) : BriefSegment()

    val displayText: String
        get() = when (this) {
            is Text -> text
            is Link -> text
        }

    val linkURL: String?
        get() = if (this is Link) url else null

    open val itemID: String?
        get() = null

    val identity: String
        get() = when (this) {
            is Text -> "t:$text"
            is Link -> "l:$text|$url|${itemID ?: ""}"
        }
}
