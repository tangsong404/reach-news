package com.tangsong404.reachnews.features.ask

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.LoadingLine
import com.tangsong404.reachnews.design.MessageStateKind
import com.tangsong404.reachnews.design.MessageStateView
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.AskRole
import com.tangsong404.reachnews.domain.AskTurn
import com.tangsong404.reachnews.domain.DisplayTime
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.state.AskStore
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AskView(
    store: AskStore,
    onBack: () -> Unit
) {
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()

    LaunchedEffect(Unit) {
        store.loadHistoryIfNeeded()
    }

    LaunchedEffect(store.turns.size) {
        if (store.turns.isNotEmpty()) {
            listState.animateScrollToItem(store.turns.lastIndex)
        }
    }

    Scaffold(
        containerColor = Palette.askBackground,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("ask.nav.title", locale),
                onBack = onBack
            )
        },
        bottomBar = {
            AskComposer(
                store = store,
                onSend = { scope.launch { store.send() } }
            )
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .background(Palette.askBackground)
        ) {
            when {
                store.isLoadingHistory -> {
                    LoadingLine(text = L10n.string("common.loading", locale))
                }
                store.error != null && store.turns.isEmpty() -> {
                    val error = store.error!!
                    MessageStateView(
                        title = L10n.string(error.messageKey, locale),
                        message = if (error.isOffline) L10n.string("error.offline.detail", locale) else null,
                        kind = MessageStateKind.Error(error),
                        actionTitle = L10n.string("common.retry", locale),
                        onAction = { scope.launch { store.loadHistory() } }
                    )
                }
                store.isEmpty -> {
                    MessageStateView(
                        title = L10n.string("ask.empty.title", locale),
                        message = L10n.string("ask.empty.message", locale),
                        kind = MessageStateKind.Empty
                    )
                }
                else -> {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(horizontal = 18.dp, vertical = Space.s)
                    ) {
                        if (store.hasMore) {
                            item(key = "load-more") {
                                TextButton(
                                    onClick = { scope.launch { store.loadMore() } },
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Text(
                                        text = L10n.string("ask.loadEarlier", locale),
                                        style = TypeFace.label(11.5f),
                                        color = Palette.inkSecondary
                                    )
                                }
                            }
                        }

                        itemsIndexed(store.turns, key = { _, turn -> turn.id }) { index, turn ->
                            val showDivider = index == 0 ||
                                !DisplayTime.isSameDay(turn.createdAt, store.turns[index - 1].createdAt)
                            if (showDivider) {
                                Text(
                                    text = DisplayTime.monthDayTime(turn.createdAt, locale),
                                    style = TypeFace.condensed(10.5f, weight = FontWeight.Medium),
                                    color = Palette.inkTertiary,
                                    textAlign = TextAlign.Center,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = Space.m)
                                )
                            }
                            AskBubble(turn = turn)
                        }

                        if (store.turns.lastOrNull()?.role == AskRole.ASSISTANT) {
                            item(key = "cited-materials") {
                                CitedMaterialsCard(
                                    store = store,
                                    modifier = Modifier
                                        .padding(top = Space.xs, bottom = Space.m)
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AskBubble(turn: AskTurn) {
    val isUser = turn.role == AskRole.USER
    val shape = RoundedCornerShape(
        topStart = 19.dp,
        bottomStart = if (isUser) 19.dp else 6.dp,
        bottomEnd = if (isUser) 6.dp else 19.dp,
        topEnd = 19.dp
    )

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(bottom = if (isUser) Space.l else 10.dp),
        horizontalArrangement = if (isUser) Arrangement.End else Arrangement.Start
    ) {
        Box(
            modifier = Modifier
                .widthIn(max = 310.dp)
                .clip(shape)
                .background(if (isUser) Palette.askUser else Palette.askBubble)
                .padding(horizontal = Space.l, vertical = 13.dp)
        ) {
            Text(
                text = turn.message,
                style = TypeFace.body(13.5f),
                color = if (isUser) Palette.askUserText else Palette.ink
            )
        }
    }
}

@Composable
private fun CitedMaterialsCard(
    store: AskStore,
    modifier: Modifier = Modifier
) {
    val locale = LocalAppLocale.current

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(13.dp))
            .background(Palette.askSurface)
            .padding(Space.m),
        verticalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = L10n.string("ask.cited.heading", locale),
                style = TypeFace.label(11f),
                color = Palette.inkTertiary
            )
            Spacer(modifier = Modifier.weight(1f))
            Text(
                text = L10n.format("ask.cited.count", locale, store.lastCitedItemIDs.size),
                style = TypeFace.condensed(10.5f, weight = FontWeight.Medium),
                color = Palette.inkTertiary
            )
        }

        if (store.lastCitedItemIDs.isEmpty()) {
            Text(
                text = L10n.string("ask.cited.empty", locale),
                style = TypeFace.body(11.5f),
                color = Palette.inkTertiary
            )
        } else {
            store.lastCitedItemIDs.forEachIndexed { index, itemID ->
                Row(
                    verticalAlignment = Alignment.Top,
                    horizontalArrangement = Arrangement.spacedBy(Space.s),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text(
                        text = ('A' + (index % 26)).toString(),
                        style = TypeFace.condensed(10f, weight = FontWeight.Bold),
                        color = Palette.inkTertiary,
                        modifier = Modifier
                            .width(12.dp)
                            .padding(top = 2.dp)
                    )
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(1.dp)
                    ) {
                        Text(
                            text = store.materialTitle(itemID),
                            style = TypeFace.body(12.5f),
                            color = Palette.ink,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        store.materialHost(itemID)?.let { host ->
                            Text(
                                text = host,
                                style = TypeFace.condensed(10f, weight = FontWeight.Medium),
                                color = Palette.inkTertiary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }

        if (store.lastAnswerWasDeterministic) {
            Text(
                text = L10n.string("ask.cited.deterministic", locale),
                style = TypeFace.body(10.5f),
                color = Palette.inkTertiary,
                modifier = Modifier.padding(top = 2.dp)
            )
        }
    }
}

@Composable
private fun AskComposer(
    store: AskStore,
    onSend: () -> Unit
) {
    val locale = LocalAppLocale.current

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Palette.askBackground)
            .navigationBarsPadding()
            .imePadding(),
        verticalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        store.sendFailureMessageKey?.let { failureKey ->
            InlineNotice(
                text = L10n.string(failureKey, locale),
                kind = InlineNoticeKind.ERROR,
                modifier = Modifier.padding(horizontal = Space.m)
            )
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp)
                .padding(top = Space.m, bottom = Space.s),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(Space.s)
        ) {
            // "+" button matching mockup
            Box(
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape)
                    .background(Palette.askSurface)
                    .clickable { /* reserved */ },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Default.Add,
                    contentDescription = L10n.string("ask.composer.add", locale),
                    tint = Palette.inkSecondary,
                    modifier = Modifier.size(18.dp)
                )
            }

            // Text input
            Box(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(20.dp))
                    .background(Palette.askSurface)
                    .padding(horizontal = Space.l, vertical = 10.dp),
                contentAlignment = Alignment.CenterStart
            ) {
                BasicTextField(
                    value = store.draft,
                    onValueChange = { store.draft = it },
                    maxLines = 4,
                    textStyle = TypeFace.body(13f).copy(color = Palette.ink),
                    cursorBrush = SolidColor(Palette.ink),
                    modifier = Modifier.fillMaxWidth(),
                    decorationBox = { innerTextField ->
                        Box(contentAlignment = Alignment.CenterStart) {
                            if (store.draft.isEmpty()) {
                                Text(
                                    text = L10n.string("ask.composer.placeholder", locale),
                                    style = TypeFace.body(13f),
                                    color = Palette.inkTertiary
                                )
                            }
                            innerTextField()
                        }
                    }
                )
            }

            // Send button
            Box(
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape)
                    .background(if (store.canSend) Palette.ink else Palette.askSurface)
                    .clickable(enabled = store.canSend, onClick = onSend),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = if (store.isSending) Icons.Default.MoreHoriz else Icons.Default.ArrowUpward,
                    contentDescription = L10n.string("ask.composer.send", locale),
                    tint = if (store.canSend) Palette.canvas else Palette.inkTertiary,
                    modifier = Modifier.size(16.dp)
                )
            }
        }
    }
}
