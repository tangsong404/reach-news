package com.tangsong404.reachnews.features.channels

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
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
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.unit.dp
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.ChannelColorRow
import com.tangsong404.reachnews.design.ChannelToggle
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.FieldBox
import com.tangsong404.reachnews.design.GlassPillButton
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.SelectorRow
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.features.connectors.ConnectorSettingsScreen
import com.tangsong404.reachnews.state.ChannelStore
import kotlinx.coroutines.launch

@Composable
fun ChannelCreateSheet(
    store: ChannelStore,
    eventHeading: String? = null,
    onCreated: (Channel) -> Unit,
    onBack: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()

    var name by remember(eventHeading) { mutableStateOf(eventHeading.orEmpty()) }
    var prompt by remember(eventHeading) {
        mutableStateOf(
            if (eventHeading != null) L10n.format("brief.heading.track.prompt", locale, eventHeading)
            else ""
        )
    }
    var tone by remember { mutableStateOf("") }
    var schedule by remember { mutableStateOf(Schedule()) }
    var selectedSkillIDs by remember { mutableStateOf<Set<String>>(emptySet()) }
    var enabled by remember { mutableStateOf(false) }
    var showsSkillPicker by remember { mutableStateOf(false) }
    var selectedColorIndex by remember { mutableIntStateOf(0) }
    var showSkillValidation by remember { mutableStateOf(false) }
    var showsCredentialConfirm by remember { mutableStateOf(false) }
    var connectorDetailID by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        store.loadCreationOptions()
        env.connectors.load()
        selectedColorIndex = env.channelColors.suggestedIndex()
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

    val canSubmit = name.trim().isNotEmpty() && prompt.trim().isNotEmpty() && !store.isCreating

    val unconfiguredConnectors = env.connectors.unconfiguredConnectors(selectedSkillIDs)

    fun submitCreate() {
        if (store.isCreating) return
        if (name.trim().isEmpty() || prompt.trim().isEmpty()) return
        scope.launch {
            val created = store.create(
                name = name.trim(),
                prompt = prompt.trim(),
                tone = tone,
                schedule = schedule,
                collectorSkillIDs = selectedSkillIDs.toList(),
                enabled = enabled
            )
            if (created != null) {
                env.channelColors.setColorIndex(selectedColorIndex, created.id)
                onCreated(created)
                onBack()
            } else {
                env.connectors.load()
            }
        }
    }

    val selectedNames = store.collectorSkills
        .filter { selectedSkillIDs.contains(it.id) }
        .map { it.name }

    val summaryText = when {
        selectedNames.isEmpty() -> L10n.string("channelEdit.connectors.none", locale)
        selectedNames.size <= 2 -> selectedNames.joinToString(", ")
        else -> L10n.format("channelEdit.connectors.someSelected", locale, selectedNames.size)
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("channel.create.title", locale),
                onBack = onBack,
                trailing = {
                    GlassPillButton(
                        text = L10n.string("channel.create.submit", locale),
                        enabled = canSubmit,
                        loading = store.isCreating,
                        onClick = {
                            if (store.isCreating) return@GlassPillButton
                            if (name.trim().isEmpty() || prompt.trim().isEmpty()) return@GlassPillButton
                            if (enabled && selectedSkillIDs.isEmpty()) {
                                showSkillValidation = true
                                return@GlassPillButton
                            }
                            if (unconfiguredConnectors.isNotEmpty()) {
                                showsCredentialConfirm = true
                                return@GlassPillButton
                            }
                            submitCreate()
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
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.l)
                .padding(top = Space.l, bottom = Space.xxl),
            verticalArrangement = Arrangement.spacedBy(20.dp)
        ) {
            store.createError?.let { error ->
                InlineNotice(
                    text = L10n.string(error.messageKey, locale),
                    detail = error.detailText,
                    kind = InlineNoticeKind.ERROR
                )
            }

            FormField(title = L10n.string("channelEdit.name", locale)) {
                FieldBox {
                    BasicTextField(
                        value = name,
                        onValueChange = { name = it },
                        singleLine = true,
                        textStyle = TypeFace.body(15f).copy(color = Palette.ink),
                        cursorBrush = SolidColor(Palette.ink),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }

            FormField(title = L10n.string("channelEdit.prompt", locale)) {
                FieldBox(minHeight = 132.dp) {
                    BasicTextField(
                        value = prompt,
                        onValueChange = { prompt = it },
                        textStyle = TypeFace.body(15f).copy(color = Palette.ink),
                        cursorBrush = SolidColor(Palette.ink),
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 106.dp)
                    )
                }
            }

            FormField(title = L10n.string("channelEdit.tone", locale)) {
                FieldBox(minHeight = 52.dp) {
                    BasicTextField(
                        value = tone,
                        onValueChange = { tone = it },
                        maxLines = 4,
                        textStyle = TypeFace.body(15f).copy(color = Palette.ink),
                        cursorBrush = SolidColor(Palette.ink),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }

            FormField(title = L10n.string("collector.sources", locale)) {
                Column(verticalArrangement = Arrangement.spacedBy(Space.xs)) {
                    SelectorRow(
                        text = summaryText,
                        isPlaceholder = selectedSkillIDs.isEmpty(),
                        onClick = { showsSkillPicker = true }
                    )
                    val selectedSkills = remember(selectedSkillIDs, store.collectorSkills) {
                        store.collectorSkills.filter { selectedSkillIDs.contains(it.id) }
                    }
                    ConnectorIconStack(skills = selectedSkills)
                    UnconfiguredConnectorRows(
                        connectors = unconfiguredConnectors,
                        onOpenConnector = { connectorID -> connectorDetailID = connectorID }
                    )
                    if (showSkillValidation && selectedSkillIDs.isEmpty()) {
                        Text(
                            text = L10n.string("collector.bindingRequired", locale),
                            style = TypeFace.footnote,
                            color = Palette.failedForeground
                        )
                    }
                }
            }

            FormField(title = L10n.string("channelEdit.schedule", locale)) {
                ScheduleEditor(
                    schedule = schedule,
                    onScheduleChange = { schedule = it }
                )
            }

            FormField(title = L10n.string("channelEdit.color", locale)) {
                ChannelColorRow(
                    selection = selectedColorIndex,
                    onSelectionChange = { selectedColorIndex = it }
                )
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = Space.xs),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = L10n.string("collector.enable", locale),
                    style = TypeFace.body(15f),
                    color = Palette.ink,
                    modifier = Modifier.weight(1f)
                )
                ChannelToggle(
                    isOn = enabled,
                    isPending = false,
                    onToggle = { enabled = it }
                )
            }
        }
    }

    if (showsCredentialConfirm && unconfiguredConnectors.isNotEmpty()) {
        UnconfiguredConnectorAlertDialog(
            connectors = unconfiguredConnectors,
            onGoConnect = {
                showsCredentialConfirm = false
                unconfiguredConnectors.firstOrNull()?.let { connectorDetailID = it.id }
            },
            onContinue = {
                showsCredentialConfirm = false
                submitCreate()
            },
            onCancel = { showsCredentialConfirm = false }
        )
    }

    if (showsSkillPicker) {
        CollectorSkillPicker(
            skills = store.collectorSkills,
            selection = selectedSkillIDs.toList(),
            onSelectionChange = { selectedSkillIDs = it.toSet() },
            onDismiss = { showsSkillPicker = false }
        )
    }
}
