package com.tangsong404.reachnews.features.ask

import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.Article
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Restore
import androidx.compose.material.icons.outlined.Save
import androidx.compose.material.icons.outlined.Link
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.tangsong404.reachnews.R
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.BrandMark
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.GlassPillButton
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.LoadingLine
import com.tangsong404.reachnews.design.NavCircleButton
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.AskMessage
import com.tangsong404.reachnews.domain.AskProposal
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.features.briefdetail.MarkdownBodyView
import com.tangsong404.reachnews.features.connectors.ConnectorSettingsScreen
import com.tangsong404.reachnews.state.AskAgentStore
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun AskAgentHomeView(
    store: AskAgentStore,
    sourceBrief: Brief? = null,
    initialQuestion: String? = null,
    isRoot: Boolean = false,
    onBack: () -> Unit = {}
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()

    var attachedBrief by remember(sourceBrief?.id) { mutableStateOf(sourceBrief) }
    var showsManagement by remember { mutableStateOf(false) }
    var showsConnectors by remember { mutableStateOf(false) }
    var showsSearch by remember { mutableStateOf(false) }
    var editingPrompt by remember { mutableStateOf(false) }
    var initialHandled by remember(initialQuestion) { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        store.activate()
    }

    LaunchedEffect(store.available, initialQuestion, initialHandled) {
        val q = initialQuestion?.trim()
        if (store.available && !store.restricted && !q.isNullOrEmpty() && !initialHandled) {
            initialHandled = true
            store.draft = q
            store.send(sourceBriefID = attachedBrief?.id)
        }
    }

    // Live polling while agent is busy
    LaunchedEffect(store.busy, store.available) {
        while (store.available && store.busy) {
            delay(1500L)
            store.refreshConversation()
        }
    }

    LaunchedEffect(store.messages.size) {
        if (store.messages.isNotEmpty()) {
            listState.animateScrollToItem(store.messages.lastIndex)
        }
    }

    if (editingPrompt) {
        AskPersonalPromptView(
            store = store,
            onBack = { editingPrompt = false }
        )
        return
    }

    if (showsManagement) {
        AskAgentManagementView(
            store = store,
            onEditPrompt = { editingPrompt = true },
            onBack = { showsManagement = false }
        )
        return
    }

    if (showsConnectors) {
        ConnectorSettingsScreen(
            store = env.connectors,
            onBack = { showsConnectors = false }
        )
        return
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Palette.askBackground)
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            // Floating header with Reach identity pill (matching video)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .statusBarsPadding()
                    .padding(horizontal = Space.l, vertical = Space.s),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (!isRoot) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(Space.xs),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        NavCircleButton(
                            icon = Icons.AutoMirrored.Filled.KeyboardArrowLeft,
                            label = "Back",
                            onClick = onBack
                        )
                        NavCircleButton(
                            icon = Icons.Outlined.Link,
                            label = L10n.string("me.connectors", locale),
                            onClick = { showsConnectors = true },
                            modifier = Modifier.testTag("ask_connector_settings")
                        )
                    }
                } else {
                    NavCircleButton(
                        icon = Icons.Outlined.Link,
                        label = L10n.string("me.connectors", locale),
                        onClick = { showsConnectors = true },
                        modifier = Modifier.testTag("ask_connector_settings")
                    )
                }

                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    Row(
                        modifier = Modifier
                            .shadow(4.dp, CircleShape, ambientColor = Palette.ink.copy(alpha = 0.08f), spotColor = Palette.ink.copy(alpha = 0.08f))
                            .clip(CircleShape)
                            .background(Palette.surface.copy(alpha = 0.94f))
                            .border(0.5.dp, Palette.line, CircleShape)
                            .clickable(enabled = store.available && !store.restricted) {
                                showsManagement = true
                            }
                            .padding(horizontal = 14.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Space.s)
                    ) {
                        BrandMark(drawableRes = R.drawable.logo_mark_ink, size = 20.dp)
                        Text(
                            text = L10n.string("ask.agent.name", locale),
                            style = TypeFace.heading(15f),
                            color = Palette.ink
                        )
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(Space.xs), verticalAlignment = Alignment.CenterVertically) {
                    if (store.available && store.messages.isNotEmpty()) {
                        NavCircleButton(
                            icon = Icons.Default.Search,
                            label = L10n.string("ask.search.title", locale),
                            onClick = { showsSearch = true }
                        )
                    }
                    NavCircleButton(
                        icon = Icons.Outlined.MoreHoriz,
                        label = L10n.string("agent.manage", locale),
                        onClick = { if (store.available) showsManagement = true }
                    )
                }
            }

            // Main content
            when {
                store.loading && !store.available -> {
                    Box(modifier = Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                        LoadingLine(text = L10n.string("common.loading", locale))
                    }
                }
                !store.available || store.restricted -> {
                    Box(modifier = Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Space.m),
                            modifier = Modifier.padding(Space.xl)
                        ) {
                            BrandMark(drawableRes = R.drawable.logo_mark_ink, size = 56.dp)
                            Text(
                                text = L10n.string(
                                    if (store.restricted) "agent.restricted" else (store.errorKey ?: "agent.unavailable"),
                                    locale
                                ),
                                style = TypeFace.body(14f),
                                color = Palette.inkSecondary,
                                textAlign = TextAlign.Center
                            )
                            TextButton(onClick = { scope.launch { store.activate() } }) {
                                Text(L10n.string("common.retry", locale), style = TypeFace.heading(14f), color = Palette.ink)
                            }
                            if (store.restricted) {
                                TextButton(
                                    enabled = store.canManage,
                                    onClick = { scope.launch { store.perform("clear") } }
                                ) {
                                    Text(L10n.string("agent.clear", locale), style = TypeFace.heading(14f), color = Palette.failedForeground)
                                }
                            }
                        }
                    }
                }
                store.messages.isEmpty() -> {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth()
                            .padding(horizontal = Space.xl),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Space.m)
                        ) {
                            BrandMark(drawableRes = R.drawable.logo_mark_ink, size = 48.dp)
                            Text(
                                text = L10n.string("ask.empty.subtitle", locale),
                                style = TypeFace.body(13.5f),
                                color = Palette.inkSecondary,
                                textAlign = TextAlign.Center
                            )
                            Spacer(modifier = Modifier.size(Space.xs))
                            listOf(
                                L10n.string("ask.empty.suggestion.1", locale),
                                L10n.string("ask.empty.suggestion.2", locale),
                                L10n.string("ask.empty.suggestion.3", locale)
                            ).forEach { suggestion ->
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(Palette.surface)
                                        .border(0.5.dp, Palette.line, RoundedCornerShape(12.dp))
                                        .clickable {
                                            store.draft = suggestion
                                            scope.launch { store.send(sourceBriefID = attachedBrief?.id) }
                                        }
                                        .padding(horizontal = Space.l, vertical = Space.m)
                                ) {
                                    Text(
                                        text = suggestion,
                                        style = TypeFace.body(13.5f),
                                        color = Palette.ink
                                    )
                                }
                            }
                        }
                    }
                }
                else -> {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth(),
                        contentPadding = PaddingValues(
                            start = 18.dp,
                            end = 18.dp,
                            top = Space.s,
                            bottom = if (isRoot) 160.dp else 100.dp
                        ),
                        verticalArrangement = Arrangement.spacedBy(Space.m)
                    ) {
                        items(store.messages, key = { it.id }) { msg ->
                            AgentMessageItem(message = msg, textScale = env.textScale)
                        }

                        items(store.pendingProposals, key = { "prop-${it.id}" }) { proposal ->
                            ProposalCard(
                                proposal = proposal,
                                onApprove = { scope.launch { store.decideProposal(proposal, "approve") } },
                                onReject = { scope.launch { store.decideProposal(proposal, "reject") } }
                            )
                        }

                        if (store.busy) {
                            item(key = "working-indicator") {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(Space.s)
                                ) {
                                    CircularProgressIndicator(
                                        modifier = Modifier.size(14.dp),
                                        strokeWidth = 2.dp,
                                        color = Palette.inkSecondary
                                    )
                                    Text(
                                        text = store.state?.runningActivity?.title
                                            ?: L10n.string("ask.private.working", locale),
                                        style = TypeFace.body(13f),
                                        color = Palette.inkSecondary,
                                        modifier = Modifier.weight(1f)
                                    )
                                    TextButton(onClick = { scope.launch { store.cancelActive() } }) {
                                        Text(
                                            text = L10n.string("ask.private.stop", locale),
                                            style = TypeFace.label(12f),
                                            color = Palette.failedForeground
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom composer bar
        Column(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .background(Palette.askBackground)
                .navigationBarsPadding()
                .imePadding()
                .padding(bottom = if (isRoot) 78.dp else 8.dp)
                .padding(horizontal = 14.dp, vertical = Space.s),
            verticalArrangement = Arrangement.spacedBy(Space.xs)
        ) {
            store.errorKey?.let { key ->
                if (store.available) {
                    InlineNotice(text = L10n.string(key, locale), kind = InlineNoticeKind.ERROR)
                }
            }

            attachedBrief?.let { brief ->
                Row(
                    modifier = Modifier
                        .clip(RoundedCornerShape(10.dp))
                        .background(Palette.surface)
                        .border(0.5.dp, Palette.line, RoundedCornerShape(10.dp))
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Icon(
                        imageVector = Icons.Outlined.Article,
                        contentDescription = null,
                        tint = Palette.inkSecondary,
                        modifier = Modifier.size(14.dp)
                    )
                    Text(
                        text = brief.title,
                        style = TypeFace.label(11.5f),
                        color = Palette.ink,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    Icon(
                        imageVector = Icons.Default.Close,
                        contentDescription = null,
                        tint = Palette.inkTertiary,
                        modifier = Modifier
                            .size(14.dp)
                            .clickable { attachedBrief = null }
                    )
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(Space.s)
            ) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(22.dp))
                        .background(Palette.surface)
                        .border(0.5.dp, Palette.line, RoundedCornerShape(22.dp))
                        .padding(horizontal = Space.l, vertical = 10.dp),
                    contentAlignment = Alignment.CenterStart
                ) {
                    BasicTextField(
                        value = store.draft,
                        onValueChange = { store.draft = it },
                        maxLines = 4,
                        textStyle = TypeFace.body(14f).copy(color = Palette.ink),
                        cursorBrush = SolidColor(Palette.ink),
                        modifier = Modifier.fillMaxWidth(),
                        decorationBox = { inner ->
                            Box(contentAlignment = Alignment.CenterStart) {
                                if (store.draft.isEmpty()) {
                                    Text(
                                        text = L10n.string("ask.private.composer", locale),
                                        style = TypeFace.body(14f),
                                        color = Palette.inkTertiary
                                    )
                                }
                                inner()
                            }
                        }
                    )
                }

                val isStop = store.busy && store.draft.trim().isEmpty()
                Box(
                    modifier = Modifier
                        .size(38.dp)
                        .clip(CircleShape)
                        .background(if (store.canSend || isStop) Palette.ink else Palette.surface)
                        .border(0.5.dp, Palette.line, CircleShape)
                        .clickable(enabled = store.canSend || isStop) {
                            if (isStop) {
                                scope.launch { store.cancelActive() }
                            } else {
                                scope.launch { store.send(sourceBriefID = attachedBrief?.id) }
                            }
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = if (isStop) Icons.Default.Stop else Icons.Default.ArrowUpward,
                        contentDescription = null,
                        tint = if (store.canSend || isStop) Palette.canvas else Palette.inkTertiary,
                        modifier = Modifier.size(18.dp)
                    )
                }
            }
        }
    }

    if (showsSearch) {
        AskConversationSearchDialog(
            messages = store.messages,
            onSelect = { messageId ->
                showsSearch = false
                val idx = store.messages.indexOfFirst { it.id == messageId }
                if (idx >= 0) {
                    scope.launch { listState.animateScrollToItem(idx) }
                }
            },
            onDismiss = { showsSearch = false }
        )
    }
}

@Composable
private fun AskConversationSearchDialog(
    messages: List<AskMessage>,
    onSelect: (String) -> Unit,
    onDismiss: () -> Unit
) {
    val locale = LocalAppLocale.current
    var query by remember { mutableStateOf("") }
    val results = remember(query, messages) {
        val term = query.trim()
        if (term.isEmpty()) emptyList()
        else messages.filter { it.text.contains(term, ignoreCase = true) }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(Palette.canvas)
                .statusBarsPadding()
        ) {
            EditorialBackTopBar(
                title = L10n.string("ask.search.title", locale),
                onBack = onDismiss
            )
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text(L10n.string("ask.search.placeholder", locale)) },
                singleLine = true,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Space.l, vertical = Space.s)
            )
            if (results.isEmpty()) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text(
                        text = L10n.string(if (query.isBlank()) "ask.search.start" else "ask.search.empty", locale),
                        style = TypeFace.body(14f),
                        color = Palette.inkSecondary
                    )
                }
            } else {
                LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(Space.l),
                    verticalArrangement = Arrangement.spacedBy(Space.s)
                ) {
                    items(results, key = { it.id }) { msg ->
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(Palette.surface)
                                .border(0.5.dp, Palette.line, RoundedCornerShape(12.dp))
                                .clickable { onSelect(msg.id) }
                                .padding(Space.m),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Text(
                                text = L10n.string(if (msg.role == "user") "ask.quote.you" else "ask.agent.name", locale),
                                style = TypeFace.label(11.5f),
                                color = Palette.inkSecondary
                            )
                            Text(
                                text = msg.text,
                                style = TypeFace.body(14f),
                                color = Palette.ink,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AgentMessageItem(message: AskMessage, textScale: Float) {
    val isUser = message.role == "user"
    val uriHandler = LocalUriHandler.current
    val clipboard = LocalClipboardManager.current
    val context = LocalContext.current

    if (isUser) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.End
        ) {
            Box(
                modifier = Modifier
                    .widthIn(max = 310.dp)
                    .clip(RoundedCornerShape(topStart = 18.dp, topEnd = 18.dp, bottomStart = 18.dp, bottomEnd = 6.dp))
                    .background(Palette.askUser)
                    .padding(horizontal = Space.l, vertical = 11.dp)
            ) {
                Text(
                    text = message.text,
                    style = TypeFace.body(14f * textScale),
                    color = Palette.askUserText
                )
            }
        }
    } else {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(Space.xs)
        ) {
            MarkdownBodyView(
                markdown = message.text,
                textScale = textScale * 0.94f,
                onOpenURL = { url -> runCatching { uriHandler.openUri(url) } }
            )
            if (message.text.isNotBlank()) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Space.s)
                ) {
                    Icon(
                        imageVector = Icons.Outlined.ContentCopy,
                        contentDescription = null,
                        tint = Palette.inkTertiary,
                        modifier = Modifier
                            .size(15.dp)
                            .clickable {
                                clipboard.setText(AnnotatedString(message.text))
                                Toast.makeText(context, "Copied", Toast.LENGTH_SHORT).show()
                            }
                    )
                }
            }
        }
    }
}

@Composable
private fun ProposalCard(
    proposal: AskProposal,
    onApprove: () -> Unit,
    onReject: () -> Unit
) {
    val locale = LocalAppLocale.current
    val shape = RoundedCornerShape(14.dp)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.surface)
            .border(0.5.dp, Palette.lineStrong, shape)
            .padding(Space.m),
        verticalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        Text(
            text = proposal.summary ?: proposal.operation,
            style = TypeFace.heading(14f),
            color = Palette.ink
        )
        proposal.effects?.forEach { effect ->
            Text(
                text = "• $effect",
                style = TypeFace.body(12.5f),
                color = Palette.inkSecondary
            )
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(Space.s, Alignment.End)
        ) {
            TextButton(onClick = onReject) {
                Text(L10n.string("ask.private.reject", locale), style = TypeFace.label(13f), color = Palette.inkSecondary)
            }
            Button(
                onClick = onApprove,
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(containerColor = Palette.ink, contentColor = Palette.canvas),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 6.dp)
            ) {
                Text(L10n.string("ask.v2.allow", locale), style = TypeFace.heading(13f))
            }
        }
    }
}

// MARK: - Manage Agent

@Composable
fun AskAgentManagementView(
    store: AskAgentStore,
    onEditPrompt: () -> Unit,
    onBack: () -> Unit
) {
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    var confirmAction by remember { mutableStateOf<String?>(null) }
    var snapshotName by remember { mutableStateOf("") }
    val cardShape = RoundedCornerShape(16.dp)

    LaunchedEffect(Unit) {
        store.loadArchives(reset = true)
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("agent.manage", locale),
                onBack = onBack
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.l, vertical = Space.l),
            verticalArrangement = Arrangement.spacedBy(Space.xl)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(cardShape)
                    .background(Palette.surface)
                    .border(0.5.dp, Palette.line, cardShape)
            ) {
                ManageRow(
                    icon = Icons.Outlined.Edit,
                    title = L10n.string("agent.personalPrompt", locale),
                    onClick = onEditPrompt
                )
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(start = 48.dp))
                ManageRow(
                    icon = Icons.Outlined.Save,
                    title = L10n.string("agent.save", locale),
                    enabled = store.canManage,
                    onClick = { confirmAction = "save" }
                )
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(start = 48.dp))
                ManageRow(
                    icon = Icons.Outlined.Archive,
                    title = L10n.string("agent.archive", locale),
                    enabled = store.canManage,
                    onClick = { confirmAction = "archive" }
                )
                val exportContext = LocalContext.current
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(start = 48.dp))
                ManageRow(
                    icon = Icons.Outlined.Share,
                    title = if (locale.language.equals("zh", ignoreCase = true)) "导出对话 (Markdown)" else "Export Markdown",
                    enabled = store.messages.isNotEmpty(),
                    onClick = {
                        val md = buildString {
                            appendLine("# ${L10n.string("ask.agent.name", locale)}")
                            appendLine()
                            store.messages.forEach { msg ->
                                val speaker = L10n.string(if (msg.role == "user") "ask.quote.you" else "ask.agent.name", locale)
                                appendLine("## $speaker")
                                appendLine()
                                appendLine(msg.text)
                                appendLine()
                            }
                        }
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/markdown"
                            putExtra(Intent.EXTRA_TEXT, md)
                        }
                        exportContext.startActivity(Intent.createChooser(intent, null))
                    }
                )
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(start = 48.dp))
                ManageRow(
                    icon = Icons.Outlined.ChatBubbleOutline,
                    title = L10n.string("agent.clear", locale),
                    isDestructive = true,
                    enabled = store.canManage,
                    onClick = { confirmAction = "clear" }
                )
            }

            if (store.archives.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                    Text(
                        text = L10n.string("agent.snapshots", locale),
                        style = TypeFace.label(12f),
                        color = Palette.inkSecondary
                    )
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(cardShape)
                            .background(Palette.surface)
                            .border(0.5.dp, Palette.line, cardShape)
                    ) {
                        store.archives.forEachIndexed { index, snap ->
                            var menuExpanded by remember { mutableStateOf(false) }
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = Space.l, vertical = 14.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = snap.name.ifEmpty { snap.createdAt },
                                    style = TypeFace.body(14f),
                                    color = Palette.ink,
                                    modifier = Modifier.weight(1f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Box {
                                    Icon(
                                        imageVector = Icons.Outlined.MoreHoriz,
                                        contentDescription = null,
                                        tint = Palette.inkSecondary,
                                        modifier = Modifier
                                            .size(20.dp)
                                            .clickable { menuExpanded = true }
                                    )
                                    DropdownMenu(
                                        expanded = menuExpanded,
                                        onDismissRequest = { menuExpanded = false },
                                        containerColor = Palette.surface
                                    ) {
                                        DropdownMenuItem(
                                            text = { Text(L10n.string("agent.restore", locale), style = TypeFace.body(14f)) },
                                            leadingIcon = { Icon(Icons.Outlined.Restore, contentDescription = null) },
                                            onClick = {
                                                menuExpanded = false
                                                scope.launch { store.perform("restore", snapshotID = snap.id) }
                                            }
                                        )
                                    }
                                }
                            }
                            if (index < store.archives.lastIndex) {
                                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))
                            }
                        }
                    }
                }
            }
        }
    }

    confirmAction?.let { action ->
        AlertDialog(
            onDismissRequest = { confirmAction = null },
            containerColor = Palette.canvas,
            title = { Text(L10n.string("agent.$action", locale), style = TypeFace.heading(16f), color = Palette.ink) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                    Text(L10n.string("agent.$action.confirm", locale), style = TypeFace.body(13.5f), color = Palette.inkSecondary)
                    if (action != "clear") {
                        OutlinedTextField(
                            value = snapshotName,
                            onValueChange = { snapshotName = it },
                            placeholder = { Text(L10n.string("agent.snapshotName", locale)) },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    val name = snapshotName
                    snapshotName = ""
                    confirmAction = null
                    scope.launch { store.perform(action, name = if (action == "clear") "" else name) }
                }) {
                    Text(
                        text = L10n.string("agent.confirm", locale),
                        style = TypeFace.heading(14f),
                        color = if (action == "clear") Palette.failedForeground else Palette.ink
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmAction = null }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }
}

@Composable
private fun ManageRow(
    icon: ImageVector,
    title: String,
    isDestructive: Boolean = false,
    enabled: Boolean = true,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = Space.l, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.m)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = if (isDestructive) Palette.failedForeground else Palette.ink,
            modifier = Modifier.size(20.dp)
        )
        Text(
            text = title,
            style = TypeFace.body(15f),
            color = if (isDestructive) Palette.failedForeground else Palette.ink,
            modifier = Modifier.weight(1f)
        )
        Icon(
            imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = Palette.inkTertiary,
            modifier = Modifier.size(16.dp)
        )
    }
}

@Composable
fun AskPersonalPromptView(
    store: AskAgentStore,
    onBack: () -> Unit
) {
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    var prompt by remember { mutableStateOf(store.agent?.userPrompt.orEmpty()) }
    val version = store.agent?.promptVersion ?: 0
    var saving by remember { mutableStateOf(false) }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("agent.editPrompt", locale),
                onBack = onBack,
                trailing = {
                    GlassPillButton(
                        text = L10n.string("common.save", locale),
                        enabled = !saving && version > 0,
                        loading = saving,
                        onClick = {
                            saving = true
                            scope.launch {
                                val ok = store.updatePrompt(prompt, version)
                                saving = false
                                if (ok) onBack()
                            }
                        }
                    )
                }
            )
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(Space.l)
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 200.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(Palette.surface)
                    .border(0.5.dp, Palette.line, RoundedCornerShape(16.dp))
                    .padding(Space.l)
            ) {
                BasicTextField(
                    value = prompt,
                    onValueChange = { prompt = it },
                    textStyle = TypeFace.body(15f).copy(color = Palette.ink),
                    cursorBrush = SolidColor(Palette.ink),
                    modifier = Modifier.fillMaxWidth()
                )
            }
        }
    }
}
