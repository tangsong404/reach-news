package com.tangsong404.reachnews.app

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.Forum
import androidx.compose.material.icons.outlined.Newspaper
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.features.ask.AskAgentHomeView
import com.tangsong404.reachnews.features.briefdetail.BriefDetailView
import com.tangsong404.reachnews.features.briefs.BriefFeedView
import com.tangsong404.reachnews.features.channels.ChannelCreateSheet
import com.tangsong404.reachnews.features.channels.ChannelEditView
import com.tangsong404.reachnews.features.channels.ChannelListView
import com.tangsong404.reachnews.features.channels.DiscoverChannelDetail
import com.tangsong404.reachnews.features.channels.SubscribedChannelDetail
import com.tangsong404.reachnews.features.connection.ConnectionView
import com.tangsong404.reachnews.features.connectors.ConnectorSettingsScreen
import com.tangsong404.reachnews.features.me.AppearanceView
import com.tangsong404.reachnews.features.me.ConnectionInfoView
import com.tangsong404.reachnews.features.me.HelpAboutView
import com.tangsong404.reachnews.features.me.MeView
import com.tangsong404.reachnews.features.me.SavedBriefsView

enum class RootTab {
    BRIEFS,
    CHANNELS,
    AGENT,
    ME
}

sealed class AppRoute {
    data class BriefDetail(val brief: Brief) : AppRoute()
    data class Ask(val brief: Brief, val initialPrompt: String? = null) : AppRoute()
    data class ChannelCreate(val eventHeading: String? = null) : AppRoute()
    data class ChannelEdit(val channel: Channel) : AppRoute()
    data class SubscribedDetail(val channel: Channel) : AppRoute()
    data class DiscoverDetail(val channel: Channel) : AppRoute()
    data object MeSaved : AppRoute()
    data object MeConnectors : AppRoute()
    data object MeAppearance : AppRoute()
    data object MeHelpAbout : AppRoute()
    data object MeConnection : AppRoute()
}

@Composable
fun RootTabView() {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    var selection by remember { mutableStateOf(RootTab.BRIEFS) }

    val briefsStack = remember { mutableStateListOf<AppRoute>() }
    val channelsStack = remember { mutableStateListOf<AppRoute>() }
    val agentStack = remember { mutableStateListOf<AppRoute>() }
    val meStack = remember { mutableStateListOf<AppRoute>() }

    LaunchedEffect(Unit) {
        env.session.validateStoredSession()
        if (env.session.isSignedIn) {
            env.settings.load()
        }
    }

    LaunchedEffect(env.session.isSignedIn) {
        if (env.session.isSignedIn) {
            env.settings.load()
        } else {
            briefsStack.clear()
            channelsStack.clear()
            agentStack.clear()
            meStack.clear()
        }
    }

    if (!env.session.isSignedIn) {
        ConnectionView(session = env.session)
        return
    }

    val currentStack = when (selection) {
        RootTab.BRIEFS -> briefsStack
        RootTab.CHANNELS -> channelsStack
        RootTab.AGENT -> agentStack
        RootTab.ME -> meStack
    }
    val showBottomBar = currentStack.isEmpty()

    BackHandler(enabled = currentStack.isNotEmpty()) {
        currentStack.removeAt(currentStack.lastIndex)
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Palette.canvas)
    ) {
        when (val topRoute = currentStack.lastOrNull()) {
            null -> when (selection) {
                RootTab.BRIEFS -> BriefFeedView(
                    store = env.feed,
                    onSelectBrief = { brief -> briefsStack.add(AppRoute.BriefDetail(brief)) }
                )
                RootTab.CHANNELS -> ChannelListView(
                    store = env.channels,
                    onCreateChannel = { channelsStack.add(AppRoute.ChannelCreate()) },
                    onEditChannel = { channel -> channelsStack.add(AppRoute.ChannelEdit(channel)) },
                    onSelectSubscribed = { channel -> channelsStack.add(AppRoute.SubscribedDetail(channel)) },
                    onSelectDiscover = { channel -> channelsStack.add(AppRoute.DiscoverDetail(channel)) }
                )
                RootTab.AGENT -> AskAgentHomeView(
                    store = env.makeAgentStore(),
                    isRoot = true
                )
                RootTab.ME -> MeView(
                    onOpenSaved = { meStack.add(AppRoute.MeSaved) },
                    onOpenConnectors = { meStack.add(AppRoute.MeConnectors) },
                    onOpenAppearance = { meStack.add(AppRoute.MeAppearance) },
                    onOpenHelpAbout = { meStack.add(AppRoute.MeHelpAbout) },
                    onOpenConnection = { meStack.add(AppRoute.MeConnection) }
                )
            }

            is AppRoute.BriefDetail -> {
                val detailStore = remember(topRoute.brief.id) { env.makeDetailStore(topRoute.brief) }
                BriefDetailView(
                    brief = topRoute.brief,
                    store = detailStore,
                    onBack = { currentStack.removeAt(currentStack.lastIndex) },
                    onAsk = { initialPrompt ->
                        currentStack.add(AppRoute.Ask(topRoute.brief, initialPrompt))
                    },
                    onTrackHeading = { heading ->
                        currentStack.add(AppRoute.ChannelCreate(eventHeading = heading))
                    }
                )
            }

            is AppRoute.Ask -> {
                AskAgentHomeView(
                    store = env.makeAgentStore(),
                    sourceBrief = topRoute.brief,
                    initialQuestion = topRoute.initialPrompt,
                    isRoot = false,
                    onBack = { currentStack.removeAt(currentStack.lastIndex) }
                )
            }

            is AppRoute.ChannelCreate -> ChannelCreateSheet(
                store = env.channels,
                eventHeading = topRoute.eventHeading,
                onCreated = { created -> env.channels.replace(created) },
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )

            is AppRoute.ChannelEdit -> {
                val editor = remember(topRoute.channel.id) { env.makeChannelEditor(topRoute.channel) }
                ChannelEditView(
                    channel = topRoute.channel,
                    editor = editor,
                    onSaved = { updated -> env.channels.replace(updated) },
                    onBack = { currentStack.removeAt(currentStack.lastIndex) }
                )
            }

            is AppRoute.SubscribedDetail -> SubscribedChannelDetail(
                channel = topRoute.channel,
                onUpdated = { updated -> env.channels.replace(updated) },
                onForked = { created ->
                    env.channels.replace(created)
                    env.feed.forgetChannel(topRoute.channel.id)
                    channelsStack.clear()
                    channelsStack.add(AppRoute.ChannelEdit(created))
                },
                onUnsubscribed = {
                    env.feed.forgetChannel(topRoute.channel.id)
                    channelsStack.clear()
                },
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )

            is AppRoute.DiscoverDetail -> DiscoverChannelDetail(
                channel = topRoute.channel,
                store = env.channels,
                onSubscribed = { currentStack.removeAt(currentStack.lastIndex) },
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )

            AppRoute.MeSaved -> SavedBriefsView(
                onSelectBrief = { brief -> meStack.add(AppRoute.BriefDetail(brief)) },
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )

            AppRoute.MeConnectors -> ConnectorSettingsScreen(
                store = env.connectors,
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )

            AppRoute.MeAppearance -> AppearanceView(
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )

            AppRoute.MeHelpAbout -> HelpAboutView(
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )

            AppRoute.MeConnection -> ConnectionInfoView(
                onBack = { currentStack.removeAt(currentStack.lastIndex) }
            )
        }

        if (showBottomBar) {
            FloatingTabBar(
                selection = selection,
                onSelect = { selection = it },
                briefsLabel = L10n.string("tab.briefs", locale),
                channelsLabel = L10n.string("tab.channels", locale),
                agentLabel = L10n.string("ask.agent.name", locale),
                meLabel = L10n.string("tab.me", locale),
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 10.dp)
            )
        }
    }
}

@Composable
private fun FloatingTabBar(
    selection: RootTab,
    onSelect: (RootTab) -> Unit,
    briefsLabel: String,
    channelsLabel: String,
    agentLabel: String,
    meLabel: String,
    modifier: Modifier = Modifier
) {
    val shape = RoundedCornerShape(999.dp)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .shadow(14.dp, shape, ambientColor = Palette.ink.copy(alpha = 0.12f), spotColor = Palette.ink.copy(alpha = 0.12f))
            .clip(shape)
            .background(Palette.surface.copy(alpha = 0.96f))
            .border(0.5.dp, Palette.line, shape)
            .padding(5.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        FloatingTabItem(
            selected = selection == RootTab.BRIEFS,
            icon = Icons.Outlined.Newspaper,
            label = briefsLabel,
            onClick = { onSelect(RootTab.BRIEFS) },
            modifier = Modifier.weight(1f)
        )
        FloatingTabItem(
            selected = selection == RootTab.CHANNELS,
            icon = Icons.Outlined.Tune,
            label = channelsLabel,
            onClick = { onSelect(RootTab.CHANNELS) },
            modifier = Modifier.weight(1f)
        )
        FloatingTabItem(
            selected = selection == RootTab.AGENT,
            icon = Icons.Outlined.Forum,
            label = agentLabel,
            onClick = { onSelect(RootTab.AGENT) },
            modifier = Modifier.weight(1f)
        )
        FloatingTabItem(
            selected = selection == RootTab.ME,
            icon = Icons.Outlined.AccountCircle,
            label = meLabel,
            onClick = { onSelect(RootTab.ME) },
            modifier = Modifier.weight(1f)
        )
    }
}

@Composable
private fun FloatingTabItem(
    selected: Boolean,
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val pillShape = RoundedCornerShape(999.dp)
    Column(
        modifier = modifier
            .clip(pillShape)
            .background(if (selected) Palette.chip else androidx.compose.ui.graphics.Color.Transparent)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick
            )
            .padding(vertical = 7.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = label,
            tint = if (selected) Palette.ink else Palette.inkSecondary,
            modifier = Modifier.size(20.dp)
        )
        Text(
            text = label,
            style = TypeFace.label(10.5f).copy(
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
            ),
            color = if (selected) Palette.ink else Palette.inkSecondary
        )
    }
}
