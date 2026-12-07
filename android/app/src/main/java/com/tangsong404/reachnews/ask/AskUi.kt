package com.tangsong404.reachnews.ask

import android.content.Intent
import android.widget.TextView
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import io.noties.markwon.Markwon
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*

@Composable fun AndroidReachApp() {
    val context = LocalContext.current
    val sessions = remember { AskSessions(context) }
    var session by remember { mutableStateOf(runCatching { sessions.restored() }.getOrNull()) }
    var register by rememberSaveable { mutableStateOf(false) }
    var dark by rememberSaveable { mutableStateOf(false) }
    var editorial by rememberSaveable { mutableStateOf(true) }
    var colorful by rememberSaveable { mutableStateOf(false) }
    val accent = if (colorful) Color(0xFF8470B8) else if (dark) Color(0xFFE8E5DD) else Color(0xFF24251F)
    val colors = if (dark) darkColorScheme(primary = accent, background = if (editorial) Color(0xFF171814) else Color(0xFF121212), surface = Color(0xFF262720))
        else lightColorScheme(primary = accent, background = if (editorial) Color(0xFFFBFAF7) else Color(0xFFF5F5F5), surface = Color.White)
    MaterialTheme(colorScheme = colors) {
        Surface(Modifier.fillMaxSize(), color = colors.background) {
            val current = session
            if (current == null) {
                if (register) RegisterScreen(sessions, onBack = { register = false }) { session = it }
                else LoginScreen(sessions, onRegister = { register = true }) { session = it }
            } else key(current.token, current.baseUrl) {
                val transport = remember { HttpAskTransport(current.baseUrl, current.token) { sessions.clear() } }
                val wire = remember { AskWire(context.assets.open("ask-agent-v3.schema.json").bufferedReader().use { it.readText() }) }
                val store = remember { AskStore(transport.identity, AskApi(transport, wire), AndroidAskJournal(context, transport.identity)) }
                DisposableEffect(store) { onDispose { store.close() } }
                val state by store.state.collectAsState()
                LaunchedEffect(state.error) { if (state.error == "unauthorized") { sessions.clear(); session = null } }
                ReachTabs(store, current.userName, dark, editorial, colorful,
                    onDark = { dark = it }, onEditorial = { editorial = it }, onColor = { colorful = it },
                    onLogout = { store.close(); sessions.clear(); session = null })
            }
        }
    }
}

@Composable private fun LoginScreen(sessions: AskSessions, onRegister: () -> Unit, onLogin: (AskSession) -> Unit) {
    var name by rememberSaveable { mutableStateOf("") }
    // Password is intentionally never saveable, persisted or logged.
    var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    BoxWithConstraints(Modifier.fillMaxSize().imePadding()) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 32.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
            horizontalAlignment = Alignment.Start
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                ReachLogoMark(56.dp)
                Spacer(Modifier.width(12.dp))
                Text("Reach News", style = MaterialTheme.typography.headlineLarge, color = MaterialTheme.colorScheme.onBackground)
            }
            LoginField(label = "账号") {
                OutlinedTextField(name, { name = it }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("login-username"), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next))
            }
            LoginField(label = "密码") {
                OutlinedTextField(password, { password = it }, singleLine = true, visualTransformation = PasswordVisualTransformation(), modifier = Modifier.fillMaxWidth().testTag("login-password"), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go), keyboardActions = KeyboardActions(onGo = { if (!busy && name.isNotBlank() && password.isNotEmpty()) submitLogin(sessions, name, password, scope, { busy = it }, { error = it }, onLogin) }))
            }
            error?.let { Text(errorLabel(it), Modifier.testTag("connection-error"), color = MaterialTheme.colorScheme.error) }
            Button(enabled = !busy && name.isNotBlank() && password.isNotEmpty(), onClick = { submitLogin(sessions, name, password, scope, { busy = it }, { error = it }, onLogin) }, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("connection-submit")) {
                Text(if (busy) "登录中" else "登录")
            }
            TextButton(onClick = onRegister, modifier = Modifier.fillMaxWidth().testTag("login-go-register")) {
                Text("还没有账号？注册")
            }
        }
    }
}

@Composable private fun ReachLogoMark(size: androidx.compose.ui.unit.Dp) {
    Canvas(Modifier.size(size).clip(RoundedCornerShape(12.dp))) {
        drawRect(Color(0xFF111111)); drawRect(Color(0xFFF4F3EF), size = androidx.compose.ui.geometry.Size(size.toPx() / 2f, size.toPx() / 2f))
        val path = androidx.compose.ui.graphics.Path().apply { moveTo(size.toPx(), 0f); lineTo(size.toPx() / 2f, size.toPx() / 2f); lineTo(size.toPx(), size.toPx() / 2f); close() }
        drawPath(path, Color(0xFFF4F3EF))
    }
}

@Composable private fun RegisterScreen(sessions: AskSessions, onBack: () -> Unit, onRegistered: (AskSession) -> Unit) {
    var nickname by rememberSaveable { mutableStateOf("") }; var email by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }; var confirm by remember { mutableStateOf("") }; var invite by rememberSaveable { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }; var error by remember { mutableStateOf<String?>(null) }; val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) { TextButton(onClick = onBack) { Text("取消") }; Spacer(Modifier.weight(1f)); Text("注册", style = MaterialTheme.typography.titleLarge); Spacer(Modifier.weight(1f)); TextButton(enabled = !busy && nickname.isNotBlank() && email.isNotBlank() && password.length >= 8 && password == confirm, onClick = {
            busy = true; error = null; scope.launch { try { onRegistered(sessions.register(nickname, email, password, confirm, invite)) } catch (e: Exception) { error = e.message } finally { busy = false } }
        }) { Text(if (busy) "注册中" else "注册") } }
        RegisterField("昵称") { OutlinedTextField(nickname, { nickname = it }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("register-nickname")) }
        RegisterField("邮箱") { OutlinedTextField(email, { email = it }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("register-email"), keyboardOptions = KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Email)) }
        RegisterField("密码") { OutlinedTextField(password, { password = it }, singleLine = true, visualTransformation = PasswordVisualTransformation(), modifier = Modifier.fillMaxWidth().testTag("register-password")) }
        RegisterField("确认密码") { OutlinedTextField(confirm, { confirm = it }, singleLine = true, visualTransformation = PasswordVisualTransformation(), modifier = Modifier.fillMaxWidth().testTag("register-password-confirm")) }
        RegisterField("邀请码") { OutlinedTextField(invite, { invite = it }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("register-invite")) }
        error?.let { Text(errorLabel(it), color = MaterialTheme.colorScheme.error, modifier = Modifier.testTag("register-error")) }
    }
}

@Composable private fun RegisterField(label: String, content: @Composable () -> Unit) { Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { Text(label.uppercase(), style = MaterialTheme.typography.labelSmall); content() } }

@Composable private fun LoginField(label: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
        Text(label.uppercase(), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        content()
    }
}

private fun submitLogin(sessions: AskSessions, name: String, password: String, scope: kotlinx.coroutines.CoroutineScope, setBusy: (Boolean) -> Unit, setError: (String?) -> Unit, onLogin: (AskSession) -> Unit) {
    setBusy(true); setError(null)
    scope.launch { try { val result = sessions.login("https://reachapi.niuma.art", name, password); onLogin(result) } catch (e: Exception) { setError(e.message) } finally { setBusy(false) } }
}

@Composable private fun ReachTabs(store: AskStore, user: String, dark: Boolean, editorial: Boolean, colorful: Boolean,
    onDark: (Boolean) -> Unit, onEditorial: (Boolean) -> Unit, onColor: (Boolean) -> Unit, onLogout: () -> Unit) {
    var tab by rememberSaveable { mutableIntStateOf(1) }
    val state by store.state.collectAsState()
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(store, lifecycle, tab) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            if (tab == 1) { store.refresh(); while (true) { delay(3000); store.poll() } }
        }
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
        Box(Modifier.weight(1f)) {
            when (tab) {
                0 -> EmptyTab("日报", "连接后的日报入口将在客户端数据接入后显示；不会用示例新闻冒充你的日报。")
                1 -> AskChatScreen(store)
                2 -> EmptyTab("频道", "本轮只对齐 Ask Agent v3，频道业务保持未接入状态。")
                else -> Column(Modifier.padding(20.dp)) {
                    Text(user, style = MaterialTheme.typography.headlineMedium)
                    SettingSwitch("深色", dark, onDark)
                    SettingSwitch("编辑风", editorial, onEditorial)
                    SettingSwitch("彩色强调色", colorful, onColor)
                    TextButton(onClick = onLogout) { Text("退出登录") }
                }
            }
        }
        Surface(shape = RoundedCornerShape(32.dp), tonalElevation = 3.dp, modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                listOf("日报" to Icons.Default.MenuBook, "可及" to Icons.Default.AutoAwesome, "频道" to Icons.Default.Tune, "我的" to Icons.Default.Person).forEachIndexed { i, item ->
                    TextButton(onClick = { tab = i }, modifier = Modifier.testTag("tab-$i")) { Icon(item.second, item.first); if (tab == i) Text(item.first) }
                }
            }
        }
    }
}
@Composable private fun SettingSwitch(label: String, value: Boolean, change: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { Text(label, Modifier.weight(1f)); Switch(value, change) }
}
@Composable private fun EmptyTab(title: String, text: String) { Column(Modifier.padding(24.dp)) { Text(title, style = MaterialTheme.typography.headlineLarge); Text(text) } }

private data class Confirmation(val title: String, val scope: AskScope, val snapshotId: String? = null, val proposal: JsonObject? = null)

@Composable fun AskChatScreen(store: AskStore) {
    val state by store.state.collectAsState()
    val scope = rememberCoroutineScope()
    val keyboard = LocalSoftwareKeyboardController.current
    var route by remember { mutableStateOf("chat") }
    var draft by remember { mutableStateOf("") }
    var quote by remember { mutableStateOf<String?>(null) }
    var source by remember { mutableStateOf<String?>(null) }
    var selection by remember { mutableStateOf<String?>(null) }
    var confirmation by remember { mutableStateOf<Confirmation?>(null) }
    var localError by remember { mutableStateOf<String?>(null) }
    var focusedMessage by remember { mutableStateOf<String?>(null) }
    val currentScope = store.scope()
    LaunchedEffect(currentScope) { quote = null; draft = ""; selection = null; focusedMessage = null; confirmation = null; source = null; if (route != "chat") route = "chat" }
    BackHandler(route != "chat" || selection != null) { selection = null; route = "chat" }
    fun runJob(block: suspend () -> Unit) { scope.launch { try { localError = null; block() } catch (e: Exception) { localError = e.message } } }
    val error = localError ?: state.error
    Column(Modifier.fillMaxSize()) {
        if (route != "chat" || selection != null) Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { selection = null; route = "chat" }) { Icon(Icons.Default.ArrowBack, "返回") }
            Text(if (selection != null) "选择文本" else when (route) { "manage" -> "管理"; "prompt" -> "个人说明"; "search" -> "查找聊天"; else -> "存档" }, style = MaterialTheme.typography.titleLarge)
        }
        error?.let { Text(errorLabel(it), Modifier.padding(12.dp).testTag("ask-error"), color = MaterialTheme.colorScheme.error) }
        when {
            selection != null -> {
                SelectableText(selection!!, Modifier.weight(1f).fillMaxWidth())
                TextButton(onClick = { quote = selection; selection = null; route = "chat" }) { Text("回复引用") }
            }
            route == "prompt" -> PromptEditor(store)
            route == "manage" -> LazyColumn(Modifier.fillMaxSize().testTag("ask-management"), contentPadding = PaddingValues(16.dp)) {
                item { TextButton(onClick = { route = "prompt" }) { Text("个人说明") } }
                item { TextButton(enabled = !state.busy && !state.loading && state.pending == null && !state.restricted, onClick = { currentScope?.let { runJob { store.contextOperation("save", it) } } }) { Text("存档当前聊天") } }
                item { TextButton(enabled = !state.busy && !state.loading && state.pending == null, onClick = { currentScope?.let { confirmation = Confirmation("清空聊天", it) } }, modifier = Modifier.testTag("ask-clear")) { Text("清空聊天", color = MaterialTheme.colorScheme.error) } }
                item { Text("存档", style = MaterialTheme.typography.titleMedium) }
                if (state.archives.isEmpty()) item { Text("暂无存档") }
                items(state.archives, key = { it.text("id") }) { archive ->
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        TextButton(enabled = archive.flag("available"), onClick = { currentScope?.let { confirmation = Confirmation("还原存档", it, archive.text("id")) } }, modifier = Modifier.weight(1f)) { Text(archive.text("name").ifBlank { "未命名" }) }
                        TextButton(onClick = { runJob { val d = store.archiveDetail(archive.text("id")); selection = d.rows("messages").joinToString("\n\n") { it.text("text") } } }) { Text("预览") }
                        TextButton(onClick = { localError = "unsupported" }) { Text("删除") }
                    }
                }
            }
            route == "search" -> SearchPage(state.messages, onSelect = { focusedMessage = it; route = "chat" })
            else -> Box(Modifier.fillMaxSize().imePadding()) {
                val list = rememberLazyListState()
                val messages = if (state.restricted) emptyList() else state.messages
                LaunchedEffect(focusedMessage, messages.size) { focusedMessage?.let { id -> messages.indexOfFirst { it.text("id") == id }.takeIf { it >= 0 }?.let { list.scrollToItem(it) } } }
                LazyColumn(Modifier.fillMaxSize().testTag("ask-messages"), state = list, contentPadding = PaddingValues(top = 76.dp, bottom = if (quote != null || source != null) 180.dp else 116.dp)) {
                    if (state.loading && messages.isEmpty()) item { CircularProgressIndicator(Modifier.padding(24.dp)) }
                    if (!state.loading && messages.isEmpty()) item { Text(if (state.restricted) "来源访问已撤销，可在管理中清空当前聊天" else "开始与可及聊天", Modifier.padding(24.dp)) }
                    items(messages, key = { it.text("id") }) { message -> MessageBubble(message, onReply = { quote = it }, onSelect = { selection = it }) }
                    items(state.proposals.filter { it.text("status") == "pending" }, key = { "proposal-${it.text("id")}" }) { proposal ->
                        Card(Modifier.padding(16.dp).fillMaxWidth()) {
                            Column(Modifier.padding(16.dp)) {
                                Text(proposal.optionalText("summary") ?: "审批请求")
                                Row {
                                    TextButton(enabled = state.pending == null, onClick = { currentScope?.let { confirmation = Confirmation("确认批准", it, proposal = proposal) } }) { Text("批准") }
                                    TextButton(enabled = state.pending == null, onClick = { currentScope?.let { runJob { store.decide(proposal, "reject", it) } } }) { Text("拒绝") }
                                }
                            }
                        }
                    }
                    item { AskStatusBubble(state.phase) }
                }
                // Stable owner-level overlay, never nested inside a conversation item/id.
                Surface(Modifier.align(Alignment.TopStart).padding(12.dp), shape = RoundedCornerShape(28.dp), tonalElevation = 3.dp) {
                    TextButton(onClick = { keyboard?.hide(); route = "manage"; runJob { store.loadArchives() } }, modifier = Modifier.heightIn(min = 48.dp).testTag("ask-identity")) { Text("🐙", Modifier.padding(end = 8.dp)); Text("可及") }
                }
                var menu by remember { mutableStateOf(false) }
                Box(Modifier.align(Alignment.TopEnd).padding(12.dp)) {
                    FilledTonalIconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreHoriz, "聊天工具") }
                    DropdownMenu(menu, { menu = false }) {
                        DropdownMenuItem(text = { Text("查找聊天") }, onClick = { menu = false; runJob { store.refresh(); route = "search" } })
                        val context = LocalContext.current
                        DropdownMenuItem(text = { Text("导出聊天") }, onClick = { menu = false; runJob { shareText(context, store.exportCurrent()) } })
                    }
                }
                Column(Modifier.align(Alignment.BottomCenter).widthIn(max = 720.dp).padding(12.dp)) {
                    source?.let { InputChip(selected = true, onClick = { source = null }, label = { Text(it) }, trailingIcon = { Icon(Icons.Default.Close, "移除来源") }) }
                    quote?.let { Surface(shape = RoundedCornerShape(12.dp), tonalElevation = 3.dp) { Row(verticalAlignment = Alignment.CenterVertically) { Text(it.take(120), Modifier.weight(1f).padding(8.dp), maxLines = 2); IconButton(onClick = { quote = null }) { Icon(Icons.Default.Close, "取消引用") } } } }
                    if (state.pending != null) TextButton(onClick = { runJob { store.retryPending() } }) { Text("核对并重试原请求") }
                    OutlinedTextField(draft, { draft = it }, placeholder = { Text("询问可及") }, singleLine = true,
                        modifier = Modifier.fillMaxWidth().testTag("ask-input"), shape = RoundedCornerShape(28.dp),
                        enabled = !state.restricted && state.agent != null && !state.operating && state.pending == null,
                        colors = OutlinedTextFieldDefaults.colors(focusedContainerColor = MaterialTheme.colorScheme.surface, unfocusedContainerColor = MaterialTheme.colorScheme.surface),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send), keyboardActions = KeyboardActions(onSend = {
                            val text = draft; val reply = quote; val boundSource = source
                            runJob { store.send(text, boundSource, reply); if (store.state.value.pending != null || store.state.value.error == null) { draft = ""; quote = null; source = null } }
                        }))
                }
            }
        }
    }
    confirmation?.let { confirm ->
        AlertDialog(onDismissRequest = { confirmation = null }, title = { Text(confirm.title) },
            text = { Text(if (confirm.proposal != null) confirm.proposal.optionalText("summary").orEmpty() else "建议先保存当前聊天。清空不会撤销已发生的业务操作；还原会创建新聊天。") },
            confirmButton = { TextButton(onClick = {
                confirmation = null
                runJob { when {
                    confirm.proposal != null -> store.decide(confirm.proposal, "approve", confirm.scope)
                    confirm.snapshotId != null -> store.contextOperation("restore", confirm.scope, snapshotId = confirm.snapshotId)
                    else -> store.contextOperation("archive", confirm.scope)
                } }
            }) { Text(if (confirm.proposal != null) "批准" else if (confirm.snapshotId != null) "还原" else "存档并清空") } },
            dismissButton = { Row { TextButton(onClick = { confirmation = null }) { Text("取消") }; if (confirm.snapshotId == null && confirm.proposal == null) TextButton(onClick = { confirmation = null; runJob { store.contextOperation("clear", confirm.scope) } }) { Text("直接清空") } } })
    }
}

@Composable private fun PromptEditor(store: AskStore) {
    val state by store.state.collectAsState()
    val profile = state.agent
    var draft by remember { mutableStateOf(profile?.text("userPrompt").orEmpty()) }
    var version by remember { mutableLongStateOf(profile?.number("promptVersion") ?: 1) }
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize().padding(16.dp).imePadding()) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) { TextButton(onClick = {
            scope.launch { store.updatePrompt(draft, version); version = store.state.value.agent?.number("promptVersion") ?: version }
        }) { Text("保存") } }
        OutlinedTextField(draft, { draft = it }, Modifier.fillMaxWidth().weight(1f), label = { Text("个人说明") })
    }
}
@Composable private fun SearchPage(messages: List<JsonObject>, onSelect: (String) -> Unit) {
    var query by remember { mutableStateOf("") }
    Column(Modifier.padding(16.dp)) {
        OutlinedTextField(query, { query = it }, label = { Text("查找聊天") }, singleLine = true, modifier = Modifier.fillMaxWidth())
        LazyColumn { items(messages.filter { query.isNotBlank() && it.text("text").contains(query, ignoreCase = true) }, key = { it.text("id") }) { row -> TextButton(onClick = { onSelect(row.text("id")) }) { Text(row.text("text"), maxLines = 4) } } }
    }
}
@OptIn(ExperimentalFoundationApi::class)
@Composable private fun MessageBubble(message: JsonObject, onReply: (String) -> Unit, onSelect: (String) -> Unit) {
    val user = message.text("role") == "user"
    val context = LocalContext.current
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp), horizontalArrangement = if (user) Arrangement.End else Arrangement.Start) {
        if (user) Spacer(Modifier.width(48.dp))
        Box(Modifier.weight(1f, fill = false).widthIn(max = 720.dp)) {
            Surface(shape = RoundedCornerShape(18.dp), color = if (user) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surface,
                modifier = Modifier.combinedClickable(onClick = {}, onLongClick = { menu = true }).testTag("message-${message.text("id")}")) {
                if (user) Text(message.text("text"), Modifier.padding(12.dp)) else MarkdownText(message.text("text"), Modifier.padding(12.dp))
            }
            DropdownMenu(menu, { menu = false }) {
                DropdownMenuItem(text = { Text("复制") }, onClick = { menu = false; (context.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager).setPrimaryClip(android.content.ClipData.newPlainText("message", message.text("text"))) })
                DropdownMenuItem(text = { Text("分享") }, onClick = { menu = false; shareText(context, message.text("text")) })
                DropdownMenuItem(text = { Text("选择文本") }, onClick = { menu = false; onSelect(message.text("text")) })
                DropdownMenuItem(text = { Text("回复") }, onClick = { menu = false; onReply(message.text("text")) })
            }
        }
        if (!user) Spacer(Modifier.width(48.dp))
    }
}
@Composable fun AskStatusBubble(phase: String) {
    if (statusShowsDots(phase)) Row(Modifier.fillMaxWidth().padding(12.dp)) {
        Surface(shape = RoundedCornerShape(18.dp), color = MaterialTheme.colorScheme.surface, modifier = Modifier.testTag("ask-status-bubble")) {
            Text("•••", Modifier.padding(horizontal = 18.dp, vertical = 12.dp).testTag("ask-reply-dots"), style = MaterialTheme.typography.titleLarge)
        }
        Spacer(Modifier.width(48.dp))
    } else if (phase in setOf("error", "failed", "cancelled")) Text(if (phase == "cancelled") "已取消" else "执行失败", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.error)
}
@Composable private fun MarkdownText(text: String, modifier: Modifier = Modifier) {
    val ink = MaterialTheme.colorScheme.onSurface.toArgb()
    AndroidView(factory = { TextView(it) }, modifier = modifier, update = { view -> view.setTextColor(ink); if (view.tag != text) { Markwon.create(view.context).setMarkdown(view, text); view.tag = text } })
}
@Composable private fun SelectableText(text: String, modifier: Modifier = Modifier) {
    val ink = MaterialTheme.colorScheme.onSurface.toArgb()
    AndroidView(factory = { TextView(it).apply { setTextIsSelectable(true); setPadding(20,20,20,20) } }, modifier = modifier, update = { view -> view.setTextColor(ink); if (view.text.toString() != text) view.text = text })
}
private fun shareText(context: android.content.Context, text: String) { context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null)) }
private fun errorLabel(code: String): String = when (code) {
    "unsupported" -> "服务暂不支持"
    "protocol_mismatch", "https_required" -> "服务版本不受支持，或服务地址无效"
    "context_busy" -> "当前任务尚未结束"
    "context_changed" -> "聊天已切换，请重新核对"
    "prompt_version_conflict" -> "个人说明版本已变化；草稿保留，请核对后保存"
    "pending_previous_context" -> "原请求属于之前的聊天，不会自动重发到当前聊天"
    "too_many_attempts" -> "尝试过多，请稍后重试"
    "source_access_revoked" -> "来源访问权限已撤销"
    "message_too_long" -> "消息过长，草稿已保留"
    else -> code
}
