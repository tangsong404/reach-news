package com.tangsong404.reachnews.features.channels

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.Language
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.ChannelDot
import com.tangsong404.reachnews.design.ChannelTint
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.LoadingLine
import com.tangsong404.reachnews.design.MessageStateKind
import com.tangsong404.reachnews.design.MessageStateView
import com.tangsong404.reachnews.design.NavCircleButton
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.StatusChip
import com.tangsong404.reachnews.design.StatusChipStyle
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.domain.Run
import com.tangsong404.reachnews.domain.RunState
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.features.connectors.ConnectorSettingsScreen
import com.tangsong404.reachnews.state.ChannelStore
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import java.util.Locale

private data class PendingChannelToggle(
    val channel: Channel,
    val enabled: Boolean,
    val missing: List<Connector>
)

object ChannelConnectorFailureMatcher {
    private val credentialFailureMarkers = listOf(
        "尚未连接",
        "凭据无法解密",
        "采集权限或版本已改变",
        "not connected",
        "credential cannot be decrypted",
        "failed to decrypt credential",
        "collection permission or version changed",
        "collector permission or version changed",
        "collector permission or version has changed"
    )

    fun isCredentialFailure(reason: String): Boolean {
        val normalized = reason.trim().lowercase(Locale.ROOT)
        return normalized.isNotEmpty() && credentialFailureMarkers.any { normalized.contains(it) }
    }

    fun connectorFor(reason: String, channel: Channel, connectors: List<Connector>): Connector? {
        val normalized = reason.trim().lowercase(Locale.ROOT)
        if (normalized.isEmpty()) return null
        val byID = connectors.associateBy { it.id }
        val candidates = channel.collectorSkillIDs.distinct().mapNotNull { byID[it] }
        return candidates.firstOrNull {
            it.name.isNotBlank() && normalized.contains(it.name.lowercase(Locale.ROOT))
        } ?: candidates.firstOrNull {
            it.id.isNotBlank() && normalized.contains(it.id.lowercase(Locale.ROOT))
        } ?: candidates.firstOrNull { connector ->
            connector.keys.any { key ->
                key.key.isNotBlank() && normalized.contains(key.key.lowercase(Locale.ROOT))
            }
        } ?: candidates.firstOrNull()
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChannelListView(
    store: ChannelStore,
    onCreateChannel: () -> Unit,
    onEditChannel: (Channel) -> Unit,
    onSelectSubscribed: (Channel) -> Unit,
    onSelectDiscover: (Channel) -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()
    var selectedSegment by remember { mutableIntStateOf(0) } // 0 = Mine, 1 = Discover
    var pendingUnsubscribe by remember { mutableStateOf<Channel?>(null) }
    var pendingToggle by remember { mutableStateOf<PendingChannelToggle?>(null) }
    var connectorDetailID by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        store.load()
        env.connectors.load()
        while (true) {
            delay(60_000L)
            if (store.visibleChannelIDs.isNotEmpty()) {
                store.refreshVisibleRuns()
            }
        }
    }

    LaunchedEffect(listState, store.myChannels, store.subscribedChannels) {
        snapshotFlow {
            listState.layoutInfo.visibleItemsInfo
                .mapNotNull { info ->
                    val key = info.key as? String
                    when {
                        key?.startsWith("mine-") == true -> key.removePrefix("mine-")
                        key?.startsWith("sub-") == true -> key.removePrefix("sub-")
                        else -> null
                    }
                }
                .toSet()
        }.distinctUntilChanged().collect { ids ->
            store.updateVisibleChannels(ids)
            if (ids.isNotEmpty()) {
                store.refreshVisibleRuns()
            }
        }
    }

    val activeConnectorDetailID = connectorDetailID
    if (activeConnectorDetailID != null) {
        ConnectorSettingsScreen(
            store = env.connectors,
            initialConnectorID = activeConnectorDetailID,
            onBack = { connectorDetailID = null }
        )
        return
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Palette.canvas)
            .statusBarsPadding()
    ) {
        // Header: "Channels" on left, circular "+" on right
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = Space.xl)
                .padding(top = Space.m, bottom = Space.m),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = L10n.string("tab.channels", locale),
                style = TypeFace.display(28f),
                color = Palette.ink,
                modifier = Modifier.weight(1f)
            )
            val limit = env.session.capabilities.channelLimit
            if (limit == null || store.myChannels.size < limit) {
                NavCircleButton(
                    icon = Icons.Default.Add,
                    label = L10n.string("channel.create.accessibility", locale),
                    onClick = onCreateChannel
                )
            }
        }

        // Segmented pill switcher: Mine | Discover
        ChannelSegmentControl(
            selectedIndex = selectedSegment,
            mineLabel = if (locale.language.equals("zh", ignoreCase = true)) "我的" else "Mine",
            discoverLabel = if (locale.language.equals("zh", ignoreCase = true)) "发现" else "Discover",
            onSelect = { idx ->
                selectedSegment = idx
                if (idx == 1 && store.discoverableChannels.isEmpty()) {
                    scope.launch { store.loadDiscoverable() }
                }
            },
            modifier = Modifier
                .padding(horizontal = Space.xl)
                .padding(bottom = Space.m)
        )

        store.error?.let { err ->
            if (selectedSegment == 0 && store.channels.isNotEmpty()) {
                InlineNotice(
                    text = L10n.string(err.messageKey, locale),
                    detail = err.detailText,
                    modifier = Modifier
                        .padding(horizontal = Space.xl)
                        .padding(bottom = Space.s)
                )
            }
        }

        if (selectedSegment == 0) {
            // Mine tab (myChannels + subscribedChannels)
            when {
                store.isLoading && store.myChannels.isEmpty() && store.subscribedChannels.isEmpty() -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        LoadingLine(text = L10n.string("common.loading", locale))
                    }
                }
                store.error != null && store.myChannels.isEmpty() && store.subscribedChannels.isEmpty() -> {
                    val error = store.error!!
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        MessageStateView(
                            title = L10n.string(error.messageKey, locale),
                            message = if (error.isOffline) L10n.string("error.offline.detail", locale) else error.detailText,
                            kind = MessageStateKind.Error(error),
                            actionTitle = L10n.string("common.retry", locale),
                            onAction = { scope.launch { store.load() } }
                        )
                    }
                }
                store.myChannels.isEmpty() && store.subscribedChannels.isEmpty() -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        MessageStateView(
                            title = L10n.string("channel.empty.title", locale),
                            message = L10n.string("channel.empty.message", locale),
                            kind = MessageStateKind.Empty
                        )
                    }
                }
                else -> {
                    PullToRefreshBox(
                        isRefreshing = store.isLoading,
                        onRefresh = { scope.launch { store.load() } },
                        modifier = Modifier.fillMaxSize()
                    ) {
                        LazyColumn(
                            state = listState,
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(
                                start = Space.xl,
                                end = Space.xl,
                                top = Space.xs,
                                bottom = 112.dp
                            ),
                            verticalArrangement = Arrangement.spacedBy(Space.m)
                        ) {
                            items(store.myChannels, key = { "mine-${it.id}" }) { channel ->
                                ChannelCard(
                                    channel = channel,
                                    run = store.latestRun(channel.id),
                                    isPending = store.pendingChannelIDs.contains(channel.id),
                                    colorIndex = env.channelColors.displayIndex(channel),
                                    onToggle = { enabled ->
                                        val missing = env.connectors.unconfiguredConnectors(channel.collectorSkillIDs)
                                        if (missing.isNotEmpty()) {
                                            pendingToggle = PendingChannelToggle(
                                                channel = channel,
                                                enabled = enabled,
                                                missing = missing
                                            )
                                        } else {
                                            scope.launch {
                                                if (!store.setEnabled(enabled, channel.id)) {
                                                    env.connectors.load()
                                                }
                                            }
                                        }
                                    },
                                    onConfigureConnector = { connectorID -> connectorDetailID = connectorID },
                                    onClick = { onEditChannel(channel) }
                                )
                            }

                            items(store.subscribedChannels, key = { "sub-${it.id}" }) { channel ->
                                SubscribedChannelCard(
                                    channel = channel,
                                    run = store.latestRun(channel.id),
                                    isPending = store.pendingChannelIDs.contains(channel.id),
                                    colorIndex = env.channelColors.displayIndex(channel),
                                    onUnsubscribe = { pendingUnsubscribe = channel },
                                    onClick = { onSelectSubscribed(channel) }
                                )
                            }
                        }
                    }
                }
            }
        } else {
            // Discover tab
            when {
                store.isDiscovering && store.discoverableChannels.isEmpty() -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        LoadingLine(text = L10n.string("common.loading", locale))
                    }
                }
                store.discoverError != null && store.discoverableChannels.isEmpty() -> {
                    val err = store.discoverError!!
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        MessageStateView(
                            title = L10n.string(err.messageKey, locale),
                            message = err.detailText,
                            kind = MessageStateKind.Error(err),
                            actionTitle = L10n.string("common.retry", locale),
                            onAction = { scope.launch { store.loadDiscoverable() } }
                        )
                    }
                }
                store.discoverableChannels.isEmpty() -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        MessageStateView(
                            title = L10n.string("channel.section.discover", locale),
                            message = L10n.string("channel.discover.empty", locale),
                            kind = MessageStateKind.Empty
                        )
                    }
                }
                else -> {
                    PullToRefreshBox(
                        isRefreshing = store.isDiscovering,
                        onRefresh = { scope.launch { store.loadDiscoverable() } },
                        modifier = Modifier.fillMaxSize()
                    ) {
                        LazyColumn(
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(
                                start = Space.xl,
                                end = Space.xl,
                                top = Space.xs,
                                bottom = 112.dp
                            ),
                            verticalArrangement = Arrangement.spacedBy(Space.m)
                        ) {
                            items(store.discoverableChannels, key = { "disc-${it.id}" }) { channel ->
                                DiscoverableChannelRow(
                                    channel = channel,
                                    isPending = store.pendingChannelIDs.contains(channel.id),
                                    onSubscribe = {
                                        scope.launch {
                                            val index = ChannelTint.fallbackIndex(channel.id)
                                            store.subscribe(channel.id, colorIndex = index)?.let { subscribed ->
                                                env.channelColors.setColorIndex(index, subscribed.id)
                                            }
                                        }
                                    },
                                    onClick = { onSelectDiscover(channel) }
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    pendingToggle?.let { pending ->
        UnconfiguredConnectorAlertDialog(
            connectors = pending.missing,
            onGoConnect = {
                pendingToggle = null
                pending.missing.firstOrNull()?.let { connectorDetailID = it.id }
            },
            onContinue = {
                pendingToggle = null
                scope.launch {
                    if (!store.setEnabled(pending.enabled, pending.channel.id)) {
                        env.connectors.load()
                    }
                }
            },
            onCancel = { pendingToggle = null }
        )
    }

    pendingUnsubscribe?.let { target ->
        AlertDialog(
            onDismissRequest = { pendingUnsubscribe = null },
            containerColor = Palette.canvas,
            title = {
                Text(
                    text = L10n.string("subscribed.unsubscribe.confirm.title", locale),
                    style = TypeFace.heading(16f),
                    color = Palette.ink
                )
            },
            text = {
                Text(
                    text = L10n.string("subscribed.unsubscribe.confirm.message", locale),
                    style = TypeFace.body(13.5f),
                    color = Palette.inkSecondary
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    pendingUnsubscribe = null
                    scope.launch {
                        if (store.unsubscribe(target.id)) {
                            env.channelColors.forget(target.id)
                            env.feed.forgetChannel(target.id)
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
                TextButton(onClick = { pendingUnsubscribe = null }) {
                    Text(
                        text = L10n.string("common.cancel", locale),
                        style = TypeFace.body(14f),
                        color = Palette.inkSecondary
                    )
                }
            }
        )
    }
}

@Composable
private fun ChannelSegmentControl(
    selectedIndex: Int,
    mineLabel: String,
    discoverLabel: String,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val trackShape = RoundedCornerShape(999.dp)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(trackShape)
            .background(Palette.paper)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        listOf(mineLabel, discoverLabel).forEachIndexed { index, label ->
            val selected = selectedIndex == index
            Box(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(999.dp))
                    .background(if (selected) Palette.surface else androidx.compose.ui.graphics.Color.Transparent)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null
                    ) { onSelect(index) }
                    .padding(vertical = 8.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = label,
                    style = TypeFace.label(13.5f).copy(
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                    ),
                    color = if (selected) Palette.ink else Palette.inkSecondary
                )
            }
        }
    }
}

@Composable
fun ChannelCard(
    channel: Channel,
    run: Run?,
    isPending: Boolean,
    colorIndex: Int?,
    onToggle: (Boolean) -> Unit,
    onConfigureConnector: (String) -> Unit = {},
    onClick: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val shape = RoundedCornerShape(16.dp)
    val isZh = locale.language.equals("zh", ignoreCase = true)
    val unconfiguredConnectors = env.connectors.unconfiguredConnectors(channel.collectorSkillIDs)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.surface)
            .border(0.5.dp, Palette.line, shape)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.s)
        ) {
            ChannelDot(channelID = channel.id, diameter = 8.dp, colorIndex = colorIndex)
            Text(
                text = channel.name,
                style = TypeFace.heading(16f),
                color = Palette.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false)
            )
            if (channel.kind.isFollow) {
                ChannelBadge(L10n.string("channel.kind.follow", locale))
            }
        }

        if (channel.prompt.isNotEmpty()) {
            Text(
                text = channel.prompt,
                style = TypeFace.body(13f),
                color = Palette.inkSecondary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 6.dp)
            )
        }

        val statusChip = if (!channel.enabled) {
            StatusChipStyle.NEUTRAL to L10n.string("channel.state.disabled", locale)
        } else {
            RunStatusChip.make(run, locale)
        }
        val scheduleText = ScheduleDisplay.summary(channel.schedule, locale)

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.s)
        ) {
            if (statusChip != null) {
                StatusChip(style = statusChip.first, text = statusChip.second)
            }
            if (scheduleText != null) {
                Icon(
                    imageVector = Icons.Outlined.Schedule,
                    contentDescription = null,
                    tint = Palette.inkTertiary,
                    modifier = Modifier.size(14.dp)
                )
                Text(
                    text = scheduleText,
                    style = TypeFace.condensed(11.5f, weight = FontWeight.Medium),
                    color = Palette.inkTertiary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
            }
            Spacer(modifier = Modifier.weight(1f))
            ActionPillButton(
                label = if (channel.enabled) {
                    if (isZh) "停用" else "Disable"
                } else {
                    if (isZh) "启用" else "Enable"
                },
                isPending = isPending,
                onClick = { onToggle(!channel.enabled) }
            )
        }

        if (channel.warnsAboutMissingConnectors) {
            InlineNotice(
                text = L10n.string("channel.noConnectors", locale),
                modifier = Modifier.padding(top = Space.s)
            )
        }

        UnconfiguredConnectorRows(
            connectors = unconfiguredConnectors,
            onOpenConnector = onConfigureConnector,
            modifier = Modifier.padding(top = Space.s)
        )

        val failedReason = run?.takeIf { it.state == RunState.FAILED }
            ?.missedReason
            ?.rawValue
            ?.takeIf { it.isNotBlank() }
        if (failedReason != null) {
            InlineNotice(
                text = failedReason,
                kind = InlineNoticeKind.ERROR,
                modifier = Modifier
                    .padding(top = Space.s)
                    .testTag("channel_run_failure_${channel.id}")
            )
            if (channel.canEdit && ChannelConnectorFailureMatcher.isCredentialFailure(failedReason)) {
                val target = ChannelConnectorFailureMatcher.connectorFor(
                    reason = failedReason,
                    channel = channel,
                    connectors = env.connectors.connectors
                )
                if (target != null) {
                    TextButton(
                        onClick = { onConfigureConnector(target.id) },
                        modifier = Modifier.testTag("channel_run_go_connect_${channel.id}")
                    ) {
                        Text(
                            text = L10n.string("channel.connector.goConnect", locale),
                            style = TypeFace.label(12f),
                            color = Palette.accent
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun SubscribedChannelCard(
    channel: Channel,
    run: Run?,
    isPending: Boolean,
    colorIndex: Int?,
    onUnsubscribe: () -> Unit,
    onClick: () -> Unit
) {
    val locale = LocalAppLocale.current
    val shape = RoundedCornerShape(16.dp)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.surface)
            .border(0.5.dp, Palette.line, shape)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.s)
        ) {
            ChannelDot(channelID = channel.id, diameter = 8.dp, colorIndex = colorIndex)
            Text(
                text = channel.name,
                style = TypeFace.heading(16f),
                color = Palette.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false)
            )
            ChannelBadge(L10n.string("channel.kind.subscribed", locale))
            if (channel.kind.isFollow) {
                ChannelBadge(L10n.string("channel.kind.follow", locale))
            }
        }

        if (channel.prompt.isNotEmpty()) {
            Text(
                text = channel.prompt,
                style = TypeFace.body(13f),
                color = Palette.inkSecondary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 6.dp)
            )
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.s)
        ) {
            RunStatusChip.make(run, locale)?.let { (style, text) ->
                StatusChip(style = style, text = text)
            }
            ScheduleDisplay.summary(channel.schedule, locale)?.let { text ->
                Icon(
                    imageVector = Icons.Outlined.Schedule,
                    contentDescription = null,
                    tint = Palette.inkTertiary,
                    modifier = Modifier.size(14.dp)
                )
                Text(
                    text = text,
                    style = TypeFace.condensed(11.5f, weight = FontWeight.Medium),
                    color = Palette.inkTertiary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
            }
            Spacer(modifier = Modifier.weight(1f))
            ActionPillButton(
                label = L10n.string("subscribed.unsubscribe", locale),
                isPending = isPending,
                onClick = onUnsubscribe
            )
        }

        val failedReason = run?.takeIf { it.state == RunState.FAILED }
            ?.missedReason
            ?.rawValue
            ?.takeIf { it.isNotBlank() }
        if (failedReason != null) {
            InlineNotice(
                text = failedReason,
                kind = InlineNoticeKind.ERROR,
                modifier = Modifier
                    .padding(top = Space.s)
                    .testTag("subscribed_run_failure_${channel.id}")
            )
        }
    }
}

@Composable
fun DiscoverableChannelRow(
    channel: Channel,
    isPending: Boolean,
    onSubscribe: () -> Unit,
    onClick: () -> Unit
) {
    val locale = LocalAppLocale.current
    val shape = RoundedCornerShape(16.dp)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.surface)
            .border(0.5.dp, Palette.line, shape)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    ) {
        Text(
            text = channel.name,
            style = TypeFace.heading(16f),
            color = Palette.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        if (channel.prompt.isNotEmpty()) {
            Text(
                text = channel.prompt,
                style = TypeFace.body(13f),
                color = Palette.inkSecondary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 6.dp)
            )
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.s)
        ) {
            Icon(
                imageVector = Icons.Outlined.Language,
                contentDescription = null,
                tint = Palette.inkTertiary,
                modifier = Modifier.size(14.dp)
            )
            ScheduleDisplay.summary(channel.schedule, locale)?.let { text ->
                Text(
                    text = text,
                    style = TypeFace.condensed(11.5f, weight = FontWeight.Medium),
                    color = Palette.inkTertiary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
            }
            Spacer(modifier = Modifier.weight(1f))
            ActionPillButton(
                label = L10n.string("channel.subscribe.action", locale),
                isPending = isPending,
                onClick = onSubscribe
            )
        }
    }
}

@Composable
private fun ActionPillButton(
    label: String,
    isPending: Boolean,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .clip(CircleShape)
            .background(Palette.ink)
            .clickable(enabled = !isPending, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 7.dp),
        contentAlignment = Alignment.Center
    ) {
        if (isPending) {
            CircularProgressIndicator(modifier = Modifier.size(14.dp), strokeWidth = 2.dp, color = Palette.canvas)
        } else {
            Text(
                text = label,
                style = TypeFace.heading(12.5f),
                color = Palette.canvas
            )
        }
    }
}

@Composable
fun ChannelBadge(text: String) {
    Text(
        text = text,
        style = TypeFace.condensed(10f, weight = FontWeight.SemiBold),
        color = Palette.inkSecondary,
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(Palette.chip)
            .padding(horizontal = 6.dp, vertical = 2.dp)
    )
}

object RunStatusChip {
    fun make(run: Run?, locale: Locale): Pair<StatusChipStyle, String>? {
        run ?: return null
        return when (run.state) {
            RunState.QUEUED, RunState.COLLECTING, RunState.WRITING ->
                StatusChipStyle.RUNNING to L10n.string("channel.state.running", locale)
            RunState.MISSED ->
                StatusChipStyle.MISSED to L10n.string("channel.state.missed", locale)
            RunState.FAILED ->
                StatusChipStyle.FAILED to L10n.string("channel.state.failed", locale)
            RunState.PUBLISHED, RunState.CANCELLED -> null
        }
    }
}

object ScheduleDisplay {
    fun summary(schedule: Schedule, locale: Locale): String? {
        val active = schedule.activeWeekdays
        if (active.isEmpty()) return null
        val times = schedule.allTimes
        val timeText = if (times.size == 1) times[0] else times.joinToString(" / ")
        if (active.size == Schedule.weekdays.size) {
            return L10n.format("schedule.everyDay", locale, timeText)
        }
        if (active.size == 1) {
            val label = L10n.string(active[0].symbolKey, locale)
            return L10n.format("schedule.singleWeekday", locale, label, timeText)
        }
        val sep = if (locale.language.equals("zh", ignoreCase = true)) "、" else " "
        val names = active.joinToString(sep) { L10n.string(it.shortKey, locale) }
        return L10n.format("schedule.multiWeekday", locale, names, timeText)
    }
}
