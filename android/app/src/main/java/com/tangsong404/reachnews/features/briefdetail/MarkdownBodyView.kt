package com.tangsong404.reachnews.features.briefdetail

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.NotificationsActive
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Radius
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import org.commonmark.node.AbstractVisitor
import org.commonmark.node.BlockQuote
import org.commonmark.node.BulletList
import org.commonmark.node.Code
import org.commonmark.node.Emphasis
import org.commonmark.node.FencedCodeBlock
import org.commonmark.node.HardLineBreak
import org.commonmark.node.Heading
import org.commonmark.node.IndentedCodeBlock
import org.commonmark.node.Link
import org.commonmark.node.ListItem
import org.commonmark.node.Node
import org.commonmark.node.OrderedList
import org.commonmark.node.Paragraph
import org.commonmark.node.SoftLineBreak
import org.commonmark.node.StrongEmphasis
import org.commonmark.node.Text as MdText
import org.commonmark.node.ThematicBreak
import org.commonmark.parser.Parser

// MARK: - 正文 Markdown 渲染

sealed class MarkdownBlockKind {
    data object Paragraph : MarkdownBlockKind()
    data class Heading(val level: Int) : MarkdownBlockKind()
    data class ListItem(val ordered: Boolean, val ordinal: Int) : MarkdownBlockKind()
    data object CodeBlock : MarkdownBlockKind()
    data object BlockQuote : MarkdownBlockKind()
    data object ThematicBreak : MarkdownBlockKind()
}

sealed class InlineSpan {
    data class Text(
        val text: String,
        val strong: Boolean = false,
        val emphasis: Boolean = false,
        val code: Boolean = false,
        val linkUrl: String? = null
    ) : InlineSpan()
}

data class MarkdownBlock(
    val kind: MarkdownBlockKind,
    val spans: List<InlineSpan> = emptyList(),
    val literal: String = ""
) {
    val plainText: String
        get() = if (literal.isNotEmpty()) literal else spans.joinToString("") {
            when (it) {
                is InlineSpan.Text -> it.text
            }
        }
}

object MarkdownBlockBuilder {
    private val parser: Parser = Parser.builder().build()

    fun parseBlocks(markdown: String): List<MarkdownBlock> {
        if (markdown.isBlank()) return emptyList()
        val document = parser.parse(markdown)
        val blocks = mutableListOf<MarkdownBlock>()
        var node: Node? = document.firstChild
        while (node != null) {
            collectBlock(node, blocks)
            node = node.next
        }
        return blocks
    }

    private fun collectBlock(node: Node, out: MutableList<MarkdownBlock>) {
        when (node) {
            is Heading -> {
                val spans = collectInlineSpans(node)
                if (spans.isNotEmpty()) {
                    out.add(MarkdownBlock(MarkdownBlockKind.Heading(node.level), spans = spans))
                }
            }
            is Paragraph -> {
                val spans = collectInlineSpans(node)
                if (spans.any { (it as? InlineSpan.Text)?.text?.isNotBlank() == true }) {
                    out.add(MarkdownBlock(MarkdownBlockKind.Paragraph, spans = spans))
                }
            }
            is BulletList -> {
                var child: Node? = node.firstChild
                var index = 1
                while (child != null) {
                    if (child is ListItem) {
                        val spans = collectListItemSpans(child)
                        if (spans.isNotEmpty()) {
                            out.add(MarkdownBlock(MarkdownBlockKind.ListItem(ordered = false, ordinal = index), spans = spans))
                        }
                        index++
                    }
                    child = child.next
                }
            }
            is OrderedList -> {
                var child: Node? = node.firstChild
                var index = node.markerStartNumber ?: 1
                while (child != null) {
                    if (child is ListItem) {
                        val spans = collectListItemSpans(child)
                        if (spans.isNotEmpty()) {
                            out.add(MarkdownBlock(MarkdownBlockKind.ListItem(ordered = true, ordinal = index), spans = spans))
                        }
                        index++
                    }
                    child = child.next
                }
            }
            is FencedCodeBlock -> {
                val literal = node.literal.trimEnd('\n')
                if (literal.isNotEmpty()) {
                    out.add(MarkdownBlock(MarkdownBlockKind.CodeBlock, literal = literal))
                }
            }
            is IndentedCodeBlock -> {
                val literal = node.literal.trimEnd('\n')
                if (literal.isNotEmpty()) {
                    out.add(MarkdownBlock(MarkdownBlockKind.CodeBlock, literal = literal))
                }
            }
            is BlockQuote -> {
                val spans = collectInlineSpans(node)
                if (spans.isNotEmpty()) {
                    out.add(MarkdownBlock(MarkdownBlockKind.BlockQuote, spans = spans))
                }
            }
            is ThematicBreak -> {
                out.add(MarkdownBlock(MarkdownBlockKind.ThematicBreak))
            }
            else -> {
                var child: Node? = node.firstChild
                while (child != null) {
                    collectBlock(child, out)
                    child = child.next
                }
            }
        }
    }

    private fun collectListItemSpans(item: ListItem): List<InlineSpan> {
        val result = mutableListOf<InlineSpan>()
        var child: Node? = item.firstChild
        var first = true
        while (child != null) {
            if (!first) result.add(InlineSpan.Text("\n"))
            result.addAll(collectInlineSpans(child))
            first = false
            child = child.next
        }
        return result
    }

    private fun collectInlineSpans(root: Node): List<InlineSpan> {
        val result = mutableListOf<InlineSpan>()

        fun walk(node: Node, strong: Boolean, emphasis: Boolean, linkUrl: String?) {
            when (node) {
                is MdText -> {
                    if (node.literal.isNotEmpty()) {
                        result.add(InlineSpan.Text(node.literal, strong = strong, emphasis = emphasis, linkUrl = linkUrl))
                    }
                }
                is Code -> {
                    if (node.literal.isNotEmpty()) {
                        result.add(InlineSpan.Text(node.literal, strong = strong, emphasis = emphasis, code = true, linkUrl = linkUrl))
                    }
                }
                is SoftLineBreak -> result.add(InlineSpan.Text(" ", strong = strong, emphasis = emphasis, linkUrl = linkUrl))
                is HardLineBreak -> result.add(InlineSpan.Text("\n", strong = strong, emphasis = emphasis, linkUrl = linkUrl))
                is StrongEmphasis -> {
                    var c = node.firstChild
                    while (c != null) {
                        walk(c, strong = true, emphasis = emphasis, linkUrl = linkUrl)
                        c = c.next
                    }
                }
                is Emphasis -> {
                    var c = node.firstChild
                    while (c != null) {
                        walk(c, strong = strong, emphasis = true, linkUrl = linkUrl)
                        c = c.next
                    }
                }
                is Link -> {
                    var c = node.firstChild
                    while (c != null) {
                        walk(c, strong = strong, emphasis = emphasis, linkUrl = node.destination)
                        c = c.next
                    }
                }
                else -> {
                    var c = node.firstChild
                    while (c != null) {
                        walk(c, strong = strong, emphasis = emphasis, linkUrl = linkUrl)
                        c = c.next
                    }
                }
            }
        }

        var c = root.firstChild
        while (c != null) {
            walk(c, strong = false, emphasis = false, linkUrl = null)
            c = c.next
        }
        return result
    }
}

@Composable
fun MarkdownBodyView(
    markdown: String,
    textScale: Float = 1.0f,
    onOpenURL: (String) -> Unit,
    onTrackHeading: ((String) -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val blocks = remember(markdown) { MarkdownBlockBuilder.parseBlocks(markdown) }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(Space.l)
    ) {
        for (block in blocks) {
            when (val kind = block.kind) {
                is MarkdownBlockKind.Heading -> {
                    val sizes = listOf(22f, 19f, 17f, 16f, 16f, 16f)
                    val size = sizes[(kind.level - 1).coerceIn(0, 5)] * textScale
                    val headingText = block.plainText.trim()
                    if (kind.level == 2 && onTrackHeading != null && headingText.isNotEmpty()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = Space.xs),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Space.s)
                        ) {
                            Text(
                                text = buildInlineAnnotated(block.spans, onOpenURL),
                                style = TypeFace.heading(size),
                                color = Palette.ink,
                                modifier = Modifier.weight(1f, fill = false)
                            )
                            Icon(
                                imageVector = Icons.Outlined.NotificationsActive,
                                contentDescription = "Track",
                                tint = Palette.inkTertiary,
                                modifier = Modifier
                                    .size(18.dp)
                                    .clickable { onTrackHeading(headingText) }
                            )
                        }
                    } else {
                        Text(
                            text = buildInlineAnnotated(block.spans, onOpenURL),
                            style = TypeFace.heading(size),
                            color = Palette.ink,
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = Space.xs)
                        )
                    }
                }

                is MarkdownBlockKind.ListItem -> {
                    val marker = if (kind.ordered) "${maxOf(kind.ordinal, 1)}." else "•"
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(Space.s),
                        verticalAlignment = Alignment.Top
                    ) {
                        Text(
                            text = marker,
                            style = if (kind.ordered) {
                                TypeFace.condensed(14f * textScale, weight = FontWeight.SemiBold)
                            } else {
                                TypeFace.body(16f * textScale)
                            },
                            color = Palette.inkTertiary,
                            textAlign = TextAlign.End,
                            modifier = Modifier.widthIn(min = 18.dp)
                        )
                        Text(
                            text = buildInlineAnnotated(block.spans, onOpenURL),
                            style = TypeFace.body(16f * textScale).copy(lineHeight = (23f * textScale).sp),
                            color = Palette.ink,
                            modifier = Modifier.weight(1f)
                        )
                    }
                }

                MarkdownBlockKind.CodeBlock -> {
                    SelectionContainer {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(Radius.medium))
                                .background(Palette.paper)
                                .horizontalScroll(rememberScrollState())
                                .padding(Space.m)
                        ) {
                            Text(
                                text = block.literal,
                                style = TypeFace.body(13.5f * textScale).copy(
                                    fontFamily = FontFamily.Monospace,
                                    color = Palette.ink
                                )
                            )
                        }
                    }
                }

                MarkdownBlockKind.BlockQuote -> {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(IntrinsicSize.Min),
                        horizontalArrangement = Arrangement.spacedBy(Space.m)
                    ) {
                        Box(
                            modifier = Modifier
                                .width(3.dp)
                                .fillMaxHeight()
                                .background(Palette.lineStrong)
                        )
                        Text(
                            text = buildInlineAnnotated(block.spans, onOpenURL),
                            style = TypeFace.body(15f * textScale).copy(lineHeight = (21f * textScale).sp),
                            color = Palette.inkSecondary,
                            modifier = Modifier.weight(1f)
                        )
                    }
                }

                MarkdownBlockKind.ThematicBreak -> {
                    HorizontalDivider(
                        modifier = Modifier.padding(vertical = Space.xs),
                        thickness = 1.dp,
                        color = Palette.line
                    )
                }

                MarkdownBlockKind.Paragraph -> {
                    SelectionContainer {
                        Text(
                            text = buildInlineAnnotated(block.spans, onOpenURL),
                            style = TypeFace.body(16f * textScale).copy(lineHeight = (23f * textScale).sp),
                            color = Palette.ink,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            }
        }
    }
}

private fun buildInlineAnnotated(
    spans: List<InlineSpan>,
    onOpenURL: (String) -> Unit
): AnnotatedString = buildAnnotatedString {
    for (span in spans) {
        when (span) {
            is InlineSpan.Text -> {
                val style = SpanStyle(
                    fontWeight = if (span.strong) FontWeight.Bold else null,
                    fontStyle = if (span.emphasis) FontStyle.Italic else null,
                    fontFamily = if (span.code) FontFamily.Monospace else null,
                    background = if (span.code) Palette.paper else androidx.compose.ui.graphics.Color.Unspecified,
                    textDecoration = if (span.linkUrl != null) TextDecoration.Underline else null
                )
                val url = span.linkUrl
                if (url != null) {
                    withLink(
                        LinkAnnotation.Url(
                            url = url,
                            styles = TextLinkStyles(style = style),
                            linkInteractionListener = { onOpenURL(url) }
                        )
                    ) {
                        append(span.text)
                    }
                } else {
                    withStyle(style) {
                        append(span.text)
                    }
                }
            }
        }
    }
}
