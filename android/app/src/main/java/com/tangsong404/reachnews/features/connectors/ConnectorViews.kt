package com.tangsong404.reachnews.features.connectors

import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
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
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.FieldBox
import com.tangsong404.reachnews.design.GlassPillButton
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.LoadingLine
import com.tangsong404.reachnews.design.MessageStateKind
import com.tangsong404.reachnews.design.MessageStateView
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.APIErrorCode
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.ConnectorKey
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.features.channels.CollectorIconView
import com.tangsong404.reachnews.state.ConnectorStore
import kotlinx.coroutines.launch
import java.util.Locale

@Composable
fun ConnectorSettingsScreen(
    store: ConnectorStore,
    onBack: () -> Unit,
    initialConnectorID: String? = null
) {
    var selectedID by remember(initialConnectorID) { mutableStateOf(initialConnectorID) }
    var selectedKey by remember(initialConnectorID) {
        mutableStateOf(initialConnectorID?.let { store.connector(it)?.singleUnconfiguredKey?.key })
    }
    val currentID = selectedID
    val leaveDetail: () -> Unit = {
        if (initialConnectorID != null) {
            onBack()
        } else {
            selectedID = null
            selectedKey = null
        }
    }
    BackHandler {
        if (currentID != null) leaveDetail() else onBack()
    }
    if (currentID == null) {
        ConnectorListView(
            store = store,
            onSelectConnector = { connector ->
                selectedID = connector.id
                selectedKey = connector.singleUnconfiguredKey?.key
            },
            onBack = onBack
        )
    } else {
        val pendingKey = selectedKey
        if (pendingKey != null) {
            ConnectorCredentialInputView(
                connectorID = currentID,
                key = pendingKey,
                store = store,
                onBack = leaveDetail,
                onSaved = leaveDetail,
                onUnavailable = leaveDetail
            )
        } else {
            ConnectorDetailView(
                connectorID = currentID,
                store = store,
                onBack = leaveDetail,
                onUnavailable = leaveDetail
            )
        }
    }
}

@Composable
fun ConnectorListView(
    store: ConnectorStore,
    onSelectConnector: (Connector) -> Unit,
    onBack: () -> Unit
) {
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        store.load()
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("me.connectors", locale),
                onBack = onBack
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
        ) {
            store.error?.let { error ->
                if (store.connectors.isNotEmpty()) {
                    InlineNotice(
                        text = L10n.string(error.messageKey, locale),
                        detail = error.detailText,
                        kind = InlineNoticeKind.ERROR,
                        modifier = Modifier.padding(horizontal = Space.l, vertical = Space.s)
                    )
                }
            }
            when {
                store.isLoading && store.connectors.isEmpty() -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        LoadingLine(text = L10n.string("common.loading", locale))
                    }
                }
                store.error != null && store.connectors.isEmpty() -> {
                    val error = store.error!!
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        MessageStateView(
                            title = L10n.string(error.messageKey, locale),
                            message = error.detailText,
                            kind = MessageStateKind.Error(error),
                            actionTitle = L10n.string("common.retry", locale),
                            onAction = { scope.launch { store.load() } }
                        )
                    }
                }
                store.connectors.isEmpty() -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        MessageStateView(
                            title = L10n.string("connector.empty.title", locale),
                            message = L10n.string("connector.empty.message", locale),
                            kind = MessageStateKind.Empty
                        )
                    }
                }
                else -> {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(horizontal = Space.l, vertical = Space.l),
                        verticalArrangement = Arrangement.spacedBy(Space.s)
                    ) {
                        items(store.connectors, key = { it.id }) { connector ->
                            ConnectorCatalogRow(
                                connector = connector,
                                locale = locale,
                                onClick = { onSelectConnector(connector) }
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ConnectorCatalogRow(
    connector: Connector,
    locale: Locale,
    onClick: () -> Unit
) {
    val shape = RoundedCornerShape(16.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.surface)
            .border(0.5.dp, Palette.line, shape)
            .clickable(enabled = connector.hasKeys, onClick = onClick)
            .padding(horizontal = Space.l, vertical = 14.dp)
            .testTag("connector_row_${connector.id}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.m)
    ) {
        CollectorIconView(iconURLPath = connector.iconURLPath, size = 24.dp)
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = connector.name,
                style = TypeFace.heading(15f),
                color = Palette.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = L10n.string(
                    if (connector.connected) "connector.connected" else "connector.notConnected",
                    locale
                ),
                style = TypeFace.label(11.5f),
                color = if (connector.connected) Palette.inkSecondary else Palette.failedForeground
            )
        }
        if (connector.hasKeys) {
            if (connector.requiresConnection) {
                TextButton(
                    onClick = onClick,
                    modifier = Modifier.testTag("connector_connect_${connector.id}")
                ) {
                    Text(
                        text = L10n.string("connector.connect", locale),
                        style = TypeFace.label(12f),
                        color = Palette.accent
                    )
                }
            } else {
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    contentDescription = null,
                    tint = Palette.inkTertiary,
                    modifier = Modifier.size(16.dp)
                )
            }
        }
    }
}

@Composable
fun ConnectorDetailView(
    connectorID: String,
    store: ConnectorStore,
    onBack: () -> Unit,
    onUnavailable: () -> Unit = onBack
) {
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    var editingKey by remember(connectorID) { mutableStateOf<String?>(null) }
    var pendingUnbindKey by remember(connectorID) { mutableStateOf<String?>(null) }

    LaunchedEffect(connectorID) {
        store.clearSaveError()
        store.clearUnbindError()
        store.clearDetailError()
        if (store.connectors.isEmpty()) store.load()
        store.loadDetail(connectorID)
    }

    LaunchedEffect(store.detailError) {
        val error = store.detailError
        if (error != null && (error == APIError.NotFound || error is APIError.SkillNotFound)) {
            onUnavailable()
        }
    }

    val title = store.connector(connectorID)?.name
        ?: store.detail?.name
        ?: L10n.string("me.connectors", locale)

    val currentEditingKey = editingKey
    if (currentEditingKey != null) {
        ConnectorCredentialInputView(
            connectorID = connectorID,
            key = currentEditingKey,
            store = store,
            onBack = { editingKey = null },
            onSaved = { editingKey = null },
            onUnavailable = onUnavailable
        )
        return
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = title,
                onBack = onBack
            )
        }
    ) { innerPadding ->
        val entryBlocked = store.detailError?.blocksConnectorEntry() == true ||
            store.saveError?.blocksConnectorEntry() == true ||
            store.unbindError?.blocksConnectorEntry() == true
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.l)
                .padding(top = Space.l, bottom = Space.xxl),
            verticalArrangement = Arrangement.spacedBy(Space.m)
        ) {
            store.detailError?.let { error ->
                InlineNotice(
                    text = error.detailText ?: L10n.string(error.messageKey, locale),
                    kind = InlineNoticeKind.ERROR
                )
            }
            store.unbindError?.let { error ->
                InlineNotice(
                    text = error.detailText ?: L10n.string(error.messageKey, locale),
                    kind = InlineNoticeKind.ERROR
                )
            }

            val detail = store.detail
            val loadedDetail = if (detail?.id == connectorID) detail else null
            if (store.isLoadingDetail && loadedDetail == null) {
                Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    LoadingLine(text = L10n.string("common.loading", locale))
                }
            } else if (loadedDetail == null) {
                val error = store.detailError
                if (error != null) {
                    MessageStateView(
                        title = L10n.string(error.messageKey, locale),
                        message = error.detailText,
                        kind = MessageStateKind.Error(error),
                        actionTitle = L10n.string("common.retry", locale),
                        onAction = { scope.launch { store.loadDetail(connectorID) } }
                    )
                } else {
                    Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                        LoadingLine(text = L10n.string("common.loading", locale))
                    }
                }
            } else if (loadedDetail.keys.isEmpty()) {
                Text(
                    text = L10n.string("connector.connected", locale),
                    style = TypeFace.body(14f),
                    color = Palette.inkSecondary
                )
            } else {
                loadedDetail.keys.forEach { key ->
                    ConnectorKeyRow(
                        key = key,
                        locale = locale,
                        busy = store.isSaving || store.isUnbinding || entryBlocked,
                        onFill = {
                            store.clearSaveError()
                            editingKey = key.key
                        },
                        onUpdate = {
                            store.clearSaveError()
                            editingKey = key.key
                        },
                        onUnbind = {
                            store.clearUnbindError()
                            pendingUnbindKey = key.key
                        }
                    )
                }
            }
        }
    }

    pendingUnbindKey?.let { key ->
        AlertDialog(
            onDismissRequest = { if (!store.isUnbinding) pendingUnbindKey = null },
            containerColor = Palette.canvas,
            title = {
                Text(
                    text = L10n.format("connector.unbind.confirm.title", locale, key),
                    style = TypeFace.heading(16f),
                    color = Palette.ink
                )
            },
            text = {
                Text(
                    text = L10n.format("connector.unbind.confirm.message", locale, key),
                    style = TypeFace.body(13.5f),
                    color = Palette.inkSecondary
                )
            },
            confirmButton = {
                TextButton(
                    enabled = !store.isUnbinding,
                    modifier = Modifier.testTag("connector_unbind_confirm"),
                    onClick = {
                        pendingUnbindKey = null
                        scope.launch {
                            val ok = store.unbindCredential(connectorID, key)
                            if (!ok) {
                                val error = store.unbindError
                                if (error == APIError.NotFound || error is APIError.SkillNotFound) {
                                    onUnavailable()
                                }
                            }
                        }
                    }
                ) {
                    Text(
                        text = L10n.string("connector.unbind.confirm.action", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.failedForeground
                    )
                }
            },
            dismissButton = {
                TextButton(
                    enabled = !store.isUnbinding,
                    onClick = { pendingUnbindKey = null }
                ) {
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
private fun ConnectorKeyRow(
    key: ConnectorKey,
    locale: Locale,
    busy: Boolean,
    onFill: () -> Unit,
    onUpdate: () -> Unit,
    onUnbind: () -> Unit
) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Palette.surface)
            .border(0.5.dp, Palette.line, shape)
            .padding(horizontal = Space.l, vertical = 12.dp)
            .testTag("connector_key_${key.key}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.xs)
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = key.key,
                style = TypeFace.body(15f),
                color = Palette.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = L10n.string(
                    if (key.configured) "connector.connected" else "connector.notConnected",
                    locale
                ),
                style = TypeFace.label(11.5f),
                color = if (key.configured) Palette.inkSecondary else Palette.failedForeground
            )
        }
        if (key.configured) {
            TextButton(
                enabled = !busy,
                modifier = Modifier.testTag("connector_key_update_${key.key}"),
                onClick = onUpdate
            ) {
                Text(
                    text = L10n.string("connector.update", locale),
                    style = TypeFace.label(12f),
                    color = Palette.ink
                )
            }
            TextButton(
                enabled = !busy,
                modifier = Modifier.testTag("connector_key_unbind_${key.key}"),
                onClick = onUnbind
            ) {
                Text(
                    text = L10n.string("connector.unbind", locale),
                    style = TypeFace.label(12f),
                    color = Palette.failedForeground
                )
            }
        } else {
            TextButton(
                enabled = !busy,
                modifier = Modifier.testTag("connector_key_fill_${key.key}"),
                onClick = onFill
            ) {
                Text(
                    text = L10n.string("connector.fill", locale),
                    style = TypeFace.label(12f),
                    color = Palette.ink
                )
            }
        }
    }
}

@Composable
fun ConnectorCredentialInputView(
    connectorID: String,
    key: String,
    store: ConnectorStore,
    onBack: () -> Unit,
    onSaved: () -> Unit,
    onUnavailable: () -> Unit = onBack
) {
    val locale = LocalAppLocale.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var value by remember(connectorID, key) { mutableStateOf("") }

    BackHandler(enabled = !store.isSaving) {
        onBack()
    }

    LaunchedEffect(connectorID, key) {
        store.clearSaveError()
    }

    val entryDisabled = store.saveError?.blocksConnectorEntry() == true
    val canSave = value.trim().isNotEmpty() && !store.isSaving && !entryDisabled

    fun save() {
        if (!canSave) return
        val submitted = value
        scope.launch {
            val ok = store.saveCredential(connectorID, key, submitted)
            if (ok) {
                value = ""
                Toast.makeText(
                    context,
                    L10n.string("connector.connected", locale),
                    Toast.LENGTH_SHORT
                ).show()
                onSaved()
            } else {
                val error = store.saveError
                if (error != null && error.blocksConnectorEntry()) {
                    onBack()
                } else if (error == APIError.NotFound || error is APIError.SkillNotFound) {
                    onUnavailable()
                }
            }
        }
    }

    val title = store.connector(connectorID)?.name
        ?: store.detail?.name
        ?: L10n.string("me.connectors", locale)

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = title,
                onBack = onBack,
                trailing = {
                    GlassPillButton(
                        text = L10n.string("common.save", locale),
                        enabled = canSave,
                        loading = store.isSaving,
                        onClick = { save() },
                        modifier = Modifier.testTag("connector_credential_save")
                    )
                }
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.l)
                .padding(top = Space.l, bottom = Space.xxl),
            verticalArrangement = Arrangement.spacedBy(Space.l)
        ) {
            store.saveError?.let { error ->
                InlineNotice(
                    text = error.detailText ?: L10n.string(error.messageKey, locale),
                    kind = InlineNoticeKind.ERROR,
                    modifier = Modifier.testTag("connector_credential_error")
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                Text(
                    text = key,
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary
                )
                FieldBox {
                    BasicTextField(
                        value = value,
                        onValueChange = { value = it },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(
                            capitalization = KeyboardCapitalization.None,
                            autoCorrectEnabled = false,
                            keyboardType = KeyboardType.Password,
                            imeAction = ImeAction.Done
                        ),
                        keyboardActions = KeyboardActions(onDone = { save() }),
                        textStyle = TypeFace.body(15f).copy(color = Palette.ink),
                        cursorBrush = SolidColor(Palette.ink),
                        modifier = Modifier
                            .fillMaxWidth()
                            .testTag("connector_credential_input")
                    )
                }
            }
        }
    }
}

private fun APIError.blocksConnectorEntry(): Boolean {
    val code = errorCode ?: return false
    return code == APIErrorCode.SkillDisabled ||
        code == APIErrorCode.SkillDeleted ||
        code == APIErrorCode.CollectorRoleRequired ||
        code == APIErrorCode.ShellEntrypointRequired ||
        code == APIErrorCode.CollectorUnavailable ||
        code == APIErrorCode.SkillApprovalRequired
}
