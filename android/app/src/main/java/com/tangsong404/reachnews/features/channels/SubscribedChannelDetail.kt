package com.tangsong404.reachnews.features.channels

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.RemoveCircleOutline
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.ChannelColorRow
import com.tangsong404.reachnews.design.ChannelDot
import com.tangsong404.reachnews.design.ChannelTint
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.GlassPillButton
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.NavCircleButton
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Radius
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.state.ChannelStore
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SubscribedChannelDetail(
    channel: Channel,
    onUpdated: (Channel) -> Unit,
    onForked: (Channel) -> Unit,
    onUnsubscribed: () -> Unit,
    onBack: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()

    var current by remember { mutableStateOf<Channel?>(null) }
    val displayed = current ?: channel

    var showsMenu by remember { mutableStateOf(false) }
    var showsUnsubscribeConfirm by remember { mutableStateOf(false) }
    var showsForkConfirm by remember { mutableStateOf(false) }
    var isWorking by remember { mutableStateOf(false) }
    var actionError by remember { mutableStateOf<APIError?>(null) }
    var colorSelection by remember { mutableIntStateOf(env.channelColors.displayIndex(displayed)) }

    LaunchedEffect(displayed.id) {
        colorSelection = env.channelColors.displayIndex(displayed)
    }

    val connectorSummary = remember(displayed.connectors, locale) {
        val names = displayed.connectors.map { it.displayName }
        if (names.isEmpty()) L10n.string("channelEdit.connectors.none", locale)
        else names.joinToString("、")
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("subscribed.detail.title", locale),
                onBack = onBack,
                trailing = {
                    Box {
                        NavCircleButton(
                            icon = Icons.Outlined.MoreHoriz,
                            label = "More",
                            onClick = { if (!isWorking) showsMenu = true }
                        )
                        DropdownMenu(
                            expanded = showsMenu,
                            onDismissRequest = { showsMenu = false },
                            containerColor = Palette.surface
                        ) {
                            DropdownMenuItem(
                                text = {
                                    Text(
                                        text = L10n.string("subscribed.fork", locale),
                                        style = TypeFace.body(14f),
                                        color = Palette.ink
                                    )
                                },
                                leadingIcon = {
                                    Icon(
                                        imageVector = Icons.Outlined.ContentCopy,
                                        contentDescription = null,
                                        tint = Palette.ink
                                    )
                                },
                                onClick = {
                                    showsMenu = false
                                    showsForkConfirm = true
                                }
                            )
                            DropdownMenuItem(
                                text = {
                                    Text(
                                        text = L10n.string("subscribed.unsubscribe", locale),
                                        style = TypeFace.body(14f),
                                        color = Palette.failedForeground
                                    )
                                },
                                leadingIcon = {
                                    Icon(
                                        imageVector = Icons.Outlined.RemoveCircleOutline,
                                        contentDescription = null,
                                        tint = Palette.failedForeground
                                    )
                                },
                                onClick = {
                                    showsMenu = false
                                    showsUnsubscribeConfirm = true
                                }
                            )
                        }
                    }
                }
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.l)
                .padding(top = Space.l, bottom = Space.xxl),
            verticalArrangement = Arrangement.spacedBy(20.dp)
        ) {
            actionError?.let { error ->
                InlineNotice(
                    text = L10n.string(error.messageKey, locale),
                    detail = error.detailText,
                    kind = InlineNoticeKind.ERROR
                )
            }

            // Header
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Space.s)
            ) {
                ChannelDot(
                    channelID = displayed.id,
                    diameter = 10.dp,
                    colorIndex = env.channelColors.displayIndex(displayed)
                )
                Text(
                    text = displayed.name,
                    style = TypeFace.heading(19f),
                    color = Palette.ink
                )
                Text(
                    text = L10n.string("channel.kind.subscribed", locale),
                    style = TypeFace.condensed(9.5f, weight = FontWeight.SemiBold),
                    color = Palette.inkTertiary,
                    modifier = Modifier
                        .border(1.dp, Palette.lineStrong, RoundedCornerShape(4.dp))
                        .padding(horizontal = 4.dp, vertical = 1.5.dp)
                )
            }

            FormField(title = L10n.string("channelEdit.prompt", locale)) {
                ReadonlyBox(text = displayed.prompt)
            }

            FormField(title = L10n.string("channelEdit.tone", locale)) {
                ReadonlyBox(
                    text = displayed.tone.ifEmpty { L10n.string("subscribed.detail.tone.empty", locale) },
                    isPlaceholder = displayed.tone.isEmpty()
                )
            }

            FormField(title = L10n.string("channelEdit.schedule", locale)) {
                ReadonlyBox(
                    text = ScheduleDisplay.summary(displayed.schedule, locale)
                        ?: L10n.string("schedule.notSet", locale),
                    isPlaceholder = displayed.schedule.isEmpty
                )
            }

            FormField(title = L10n.string("channelEdit.connectors", locale)) {
                ReadonlyBox(
                    text = connectorSummary,
                    isPlaceholder = displayed.connectors.isEmpty()
                )
            }

            FormField(title = L10n.string("channelEdit.color", locale)) {
                ChannelColorRow(
                    selection = colorSelection,
                    onSelectionChange = { colorSelection = it },
                    enabled = !isWorking,
                    onSheetDismissed = {
                        if (isWorking) return@ChannelColorRow
                        val previous = displayed
                        if (colorSelection == ChannelTint.paletteIndex(previous.subscriptionColor)) return@ChannelColorRow
                        isWorking = true
                        actionError = null
                        scope.launch {
                            val updated = env.channels.updateSubscriptionColor(previous.id, colorSelection)
                            isWorking = false
                            if (updated != null) {
                                current = updated
                                onUpdated(updated)
                            } else {
                                colorSelection = env.channelColors.displayIndex(previous)
                                actionError = env.channels.error
                            }
                        }
                    }
                )
            }
        }
    }

    if (showsUnsubscribeConfirm) {
        AlertDialog(
            onDismissRequest = { showsUnsubscribeConfirm = false },
            containerColor = Palette.canvas,
            title = { Text(L10n.string("subscribed.unsubscribe.confirm.title", locale), style = TypeFace.heading(16f), color = Palette.ink) },
            text = { Text(L10n.string("subscribed.unsubscribe.confirm.message", locale), style = TypeFace.body(13.5f), color = Palette.inkSecondary) },
            confirmButton = {
                TextButton(onClick = {
                    showsUnsubscribeConfirm = false
                    if (isWorking) return@TextButton
                    isWorking = true
                    actionError = null
                    scope.launch {
                        val ok = env.channels.unsubscribe(displayed.id)
                        isWorking = false
                        if (ok) {
                            env.channelColors.forget(displayed.id)
                            onUnsubscribed()
                        } else {
                            actionError = env.channels.error
                        }
                    }
                }) {
                    Text(
                        text = L10n.string("subscribed.unsubscribe", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.failedForeground
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { showsUnsubscribeConfirm = false }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }

    if (showsForkConfirm) {
        AlertDialog(
            onDismissRequest = { showsForkConfirm = false },
            containerColor = Palette.canvas,
            title = { Text(L10n.string("subscribed.fork.confirm.title", locale), style = TypeFace.heading(16f), color = Palette.ink) },
            text = { Text(L10n.string("subscribed.fork.confirm.message", locale), style = TypeFace.body(13.5f), color = Palette.inkSecondary) },
            confirmButton = {
                TextButton(onClick = {
                    showsForkConfirm = false
                    if (isWorking) return@TextButton
                    isWorking = true
                    actionError = null
                    scope.launch {
                        val created = env.channels.fork(displayed.id)
                        isWorking = false
                        if (created != null) {
                            env.channelColors.forget(displayed.id)
                            env.channelColors.setColorIndex(
                                env.channelColors.displayIndex(created),
                                created.id
                            )
                            onForked(created)
                        } else {
                            actionError = env.channels.error
                        }
                    }
                }) {
                    Text(
                        text = L10n.string("subscribed.fork", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.ink
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { showsForkConfirm = false }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }
}

@Composable
private fun ReadonlyBox(
    text: String,
    isPlaceholder: Boolean = false
) {
    val shape = RoundedCornerShape(Radius.medium)
    Text(
        text = text,
        style = TypeFace.body(14f),
        color = if (isPlaceholder) Palette.inkTertiary else Palette.inkSecondary,
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.surface)
            .border(1.dp, Palette.line, shape)
            .padding(horizontal = 14.dp, vertical = 13.dp)
    )
}

@Composable
fun DiscoverChannelDetail(
    channel: Channel,
    store: ChannelStore,
    onSubscribed: () -> Unit,
    onBack: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    val isPending = store.pendingChannelIDs.contains(channel.id)

    val connectorSummary = remember(channel.connectors, locale) {
        val names = channel.connectors.map { it.displayName }
        if (names.isEmpty()) L10n.string("channelEdit.connectors.none", locale)
        else names.joinToString("、")
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("tab.channels", locale),
                onBack = onBack,
                trailing = {
                    GlassPillButton(
                        text = L10n.string("channel.subscribe.action", locale),
                        loading = isPending,
                        onClick = {
                            scope.launch {
                                val index = ChannelTint.fallbackIndex(channel.id)
                                store.subscribe(channel.id, colorIndex = index)?.let { subscribed ->
                                    env.channelColors.setColorIndex(index, subscribed.id)
                                    onSubscribed()
                                }
                            }
                        }
                    )
                }
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.l)
                .padding(top = Space.l, bottom = Space.xxl),
            verticalArrangement = Arrangement.spacedBy(20.dp)
        ) {
            Text(
                text = channel.name,
                style = TypeFace.heading(20f),
                color = Palette.ink
            )

            FormField(title = L10n.string("channelEdit.prompt", locale)) {
                ReadonlyBox(text = channel.prompt)
            }

            FormField(title = L10n.string("channelEdit.tone", locale)) {
                ReadonlyBox(
                    text = channel.tone.ifEmpty { L10n.string("subscribed.detail.tone.empty", locale) },
                    isPlaceholder = channel.tone.isEmpty()
                )
            }

            FormField(title = L10n.string("channelEdit.schedule", locale)) {
                ReadonlyBox(
                    text = ScheduleDisplay.summary(channel.schedule, locale)
                        ?: L10n.string("schedule.notSet", locale),
                    isPlaceholder = channel.schedule.isEmpty
                )
            }

            FormField(title = L10n.string("channelEdit.connectors", locale)) {
                ReadonlyBox(
                    text = connectorSummary,
                    isPlaceholder = channel.connectors.isEmpty()
                )
            }
        }
    }
}
