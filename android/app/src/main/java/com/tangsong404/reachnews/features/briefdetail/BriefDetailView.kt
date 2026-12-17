package com.tangsong404.reachnews.features.briefdetail

import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.Bookmark
import androidx.compose.material.icons.outlined.BookmarkBorder
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.OpenInBrowser
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.MetaLine
import com.tangsong404.reachnews.design.NavCircleButton
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.DisplayTime
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.state.BriefDetailStore

@Composable
fun BriefDetailView(
    brief: Brief,
    store: BriefDetailStore,
    onBack: () -> Unit,
    onAsk: (String?) -> Unit,
    onTrackHeading: (String) -> Unit = {}
) {
    val locale = LocalAppLocale.current
    val env = LocalAppEnvironment.current
    val uriHandler = LocalUriHandler.current
    val scrollState = rememberScrollState()
    var askDraft by remember { mutableStateOf("") }
    var showsSaveConfirmation by remember { mutableStateOf(false) }
    var pendingFollowHeading by remember { mutableStateOf<String?>(null) }
    var browserURL by remember { mutableStateOf<String?>(null) }

    val isSaved = env.saved.isSaved(brief.id)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Palette.canvas)
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            EditorialBackTopBar(
                title = L10n.string("brief.detail.title", locale),
                onBack = onBack,
                trailing = {
                    NavCircleButton(
                        icon = if (isSaved) Icons.Outlined.Bookmark else Icons.Outlined.BookmarkBorder,
                        label = L10n.string("me.saved", locale),
                        onClick = { showsSaveConfirmation = true }
                    )
                }
            )

            Column(
                modifier = Modifier
                    .weight(1f)
                    .verticalScroll(scrollState)
                    .padding(bottom = 110.dp)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Space.xl)
                        .padding(top = Space.m, bottom = Space.l),
                    verticalArrangement = Arrangement.spacedBy(Space.m)
                ) {
                    Text(
                        text = store.brief.title,
                        style = TypeFace.title(25f),
                        color = Palette.ink
                    )
                    store.brief.displaySummary?.let { summary ->
                        Text(
                            text = summary,
                            style = TypeFace.body(15f),
                            color = Palette.inkSecondary
                        )
                    }
                    MetaLine(text = DisplayTime.monthDayTime(store.brief.createdAt, locale))
                }

                BriefBodyView(
                    content = store.brief.body,
                    textScale = env.textScale,
                    onOpenURL = { url -> browserURL = url },
                    onTrackHeading = { heading -> pendingFollowHeading = heading },
                    modifier = Modifier
                        .padding(horizontal = Space.xl)
                        .padding(top = Space.s)
                )
            }
        }

        if (env.session.capabilities.ask) {
            Row(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .imePadding()
                    .padding(horizontal = Space.l, vertical = Space.m)
                    .shadow(12.dp, RoundedCornerShape(999.dp), ambientColor = Palette.ink.copy(alpha = 0.12f), spotColor = Palette.ink.copy(alpha = 0.12f))
                    .clip(RoundedCornerShape(999.dp))
                    .background(Palette.surface.copy(alpha = 0.96f))
                    .border(0.5.dp, Palette.line, RoundedCornerShape(999.dp))
                    .padding(horizontal = Space.l, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Space.s)
            ) {
                Icon(
                    imageVector = Icons.Outlined.ChatBubbleOutline,
                    contentDescription = null,
                    tint = Palette.inkTertiary,
                    modifier = Modifier
                        .size(18.dp)
                        .clickable { onAsk(null) }
                )
                BasicTextField(
                    value = askDraft,
                    onValueChange = { askDraft = it },
                    singleLine = true,
                    textStyle = TypeFace.body(14f).copy(color = Palette.ink),
                    cursorBrush = SolidColor(Palette.ink),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(
                        onSend = {
                            val trimmed = askDraft.trim()
                            if (trimmed.isNotEmpty()) {
                                askDraft = ""
                                onAsk(trimmed)
                            }
                        }
                    ),
                    modifier = Modifier.weight(1f),
                    decorationBox = { inner ->
                        Box(contentAlignment = Alignment.CenterStart) {
                            if (askDraft.isEmpty()) {
                                Text(
                                    text = L10n.string("ask.bar.placeholder", locale),
                                    style = TypeFace.body(14f),
                                    color = Palette.inkTertiary
                                )
                            }
                            inner()
                        }
                    }
                )
                Box(
                    modifier = Modifier
                        .size(32.dp)
                        .clip(CircleShape)
                        .background(if (askDraft.trim().isNotEmpty()) Palette.ink else Palette.chip)
                        .clickable {
                            val trimmed = askDraft.trim()
                            askDraft = ""
                            onAsk(trimmed.ifEmpty { null })
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.ArrowUpward,
                        contentDescription = L10n.string("ask.composer.send", locale),
                        tint = if (askDraft.trim().isNotEmpty()) Palette.canvas else Palette.inkSecondary,
                        modifier = Modifier.size(16.dp)
                    )
                }
            }
        }
    }

    if (showsSaveConfirmation) {
        AlertDialog(
            onDismissRequest = { showsSaveConfirmation = false },
            containerColor = Palette.canvas,
            title = {
                Text(
                    text = L10n.string(if (isSaved) "brief.save.remove.title" else "brief.save.confirm.title", locale),
                    style = TypeFace.heading(16f),
                    color = Palette.ink
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showsSaveConfirmation = false
                    env.saved.toggle(brief.id)
                }) {
                    Text(
                        text = L10n.string(if (isSaved) "brief.save.remove.action" else "brief.save.confirm.action", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.ink
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { showsSaveConfirmation = false }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }

    pendingFollowHeading?.let { heading ->
        AlertDialog(
            onDismissRequest = { pendingFollowHeading = null },
            containerColor = Palette.canvas,
            title = {
                Text(
                    text = L10n.string("brief.heading.follow.confirm.title", locale),
                    style = TypeFace.heading(16f),
                    color = Palette.ink
                )
            },
            text = {
                Text(text = heading, style = TypeFace.body(13.5f), color = Palette.inkSecondary)
            },
            confirmButton = {
                TextButton(onClick = {
                    pendingFollowHeading = null
                    onTrackHeading(heading)
                }) {
                    Text(
                        text = L10n.string("brief.heading.follow.confirm.action", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.ink
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingFollowHeading = null }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }

    browserURL?.let { targetUrl ->
        Dialog(
            onDismissRequest = { browserURL = null },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Palette.canvas)
                    .statusBarsPadding()
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Space.m, vertical = Space.s),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Space.s)
                ) {
                    NavCircleButton(
                        icon = Icons.Default.Close,
                        label = L10n.string("common.close", locale),
                        onClick = { browserURL = null }
                    )
                    Text(
                        text = targetUrl,
                        style = TypeFace.label(12f),
                        color = Palette.inkSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    NavCircleButton(
                        icon = Icons.Outlined.OpenInBrowser,
                        label = "Browser",
                        onClick = { runCatching { uriHandler.openUri(targetUrl) } }
                    )
                }
                AndroidView(
                    factory = { context ->
                        WebView(context).apply {
                            settings.javaScriptEnabled = true
                            settings.domStorageEnabled = true
                            webViewClient = WebViewClient()
                            loadUrl(targetUrl)
                        }
                    },
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                )
            }
        }
    }
}
