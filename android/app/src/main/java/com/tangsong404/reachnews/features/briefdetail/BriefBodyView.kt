package com.tangsong404.reachnews.features.briefdetail

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.BriefBody
import com.tangsong404.reachnews.domain.L10n

@Composable
fun BriefBodyView(
    content: BriefBody?,
    textScale: Float = 1.0f,
    onOpenURL: (String) -> Unit,
    onTrackHeading: ((String) -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val locale = LocalAppLocale.current
    val isReadable = content != null && !content.isEmpty

    if (isReadable && content != null) {
        MarkdownBodyView(
            markdown = content.toMarkdown(),
            textScale = textScale,
            onOpenURL = onOpenURL,
            onTrackHeading = onTrackHeading,
            modifier = modifier
        )
    } else {
        Text(
            text = L10n.string("brief.body.empty", locale),
            style = TypeFace.body(14f),
            color = Palette.inkTertiary,
            modifier = modifier
                .fillMaxWidth()
                .padding(vertical = Space.m)
        )
    }
}
