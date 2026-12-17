package com.tangsong404.reachnews.features.channels

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimeInput
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.ChannelColorRow
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.FieldBox
import com.tangsong404.reachnews.design.GlassPillButton
import com.tangsong404.reachnews.design.InlineNotice
import com.tangsong404.reachnews.design.InlineNoticeKind
import com.tangsong404.reachnews.design.NavCircleButton
import com.tangsong404.reachnews.design.NavTitle
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Radius
import com.tangsong404.reachnews.design.SelectorRow
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.features.connectors.ConnectorSettingsScreen
import com.tangsong404.reachnews.state.ChannelEditor
import kotlinx.coroutines.launch
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChannelEditView(
    channel: Channel,
    editor: ChannelEditor,
    onSaved: (Channel) -> Unit,
    onBack: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()

    var showsMenu by remember { mutableStateOf(false) }
    var showsDeleteConfirm by remember { mutableStateOf(false) }
    var isDeleting by remember { mutableStateOf(false) }
    var deleteError by remember { mutableStateOf<APIError?>(null) }
    var showsConnectorPicker by remember { mutableStateOf(false) }
    var showsCredentialConfirm by remember { mutableStateOf(false) }
    var connectorDetailID by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(channel.id) {
        val stored = env.channelColors.effectiveIndex(channel.id)
        editor.initialColorIndex = stored
        editor.currentColorIndex = stored
        if (env.channels.collectorSkills.isEmpty()) {
            env.channels.loadCreationOptions()
        }
        env.connectors.load()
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

    val unconfiguredConnectors = env.connectors.unconfiguredConnectors(editor.draft.collectorSkillIDs)

    fun saveChannel() {
        scope.launch {
            val updated = editor.save()
            if (updated != null) {
                onSaved(updated)
                onBack()
            } else {
                env.connectors.load()
            }
        }
    }

    val selectedSkillNames = env.channels.collectorSkills
        .filter { editor.draft.collectorSkillIDs.contains(it.id) }
        .map { it.name }

    val connectorSummaryText = when {
        selectedSkillNames.isEmpty() -> L10n.string("channelEdit.connectors.none", locale)
        selectedSkillNames.size <= 2 -> selectedSkillNames.joinToString(", ")
        else -> L10n.format("channelEdit.connectors.someSelected", locale, selectedSkillNames.size)
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("channelEdit.title", locale),
                onBack = onBack,
                trailing = {
                    Box {
                        NavCircleButton(
                            icon = Icons.Outlined.MoreHoriz,
                            label = "More",
                            onClick = { showsMenu = true }
                        )
                        DropdownMenu(
                            expanded = showsMenu,
                            onDismissRequest = { showsMenu = false },
                            containerColor = Palette.surface
                        ) {
                            DropdownMenuItem(
                                text = {
                                    Text(
                                        text = L10n.string("channelEdit.delete", locale),
                                        style = TypeFace.body(14f),
                                        color = Palette.failedForeground
                                    )
                                },
                                leadingIcon = {
                                    Icon(
                                        imageVector = Icons.Outlined.Delete,
                                        contentDescription = null,
                                        tint = Palette.failedForeground
                                    )
                                },
                                onClick = {
                                    showsMenu = false
                                    showsDeleteConfirm = true
                                }
                            )
                        }
                    }

                    GlassPillButton(
                        text = L10n.string("channelEdit.save", locale),
                        enabled = editor.hasChanges,
                        loading = editor.isSaving,
                        onClick = {
                            if (unconfiguredConnectors.isNotEmpty()) {
                                showsCredentialConfirm = true
                            } else {
                                saveChannel()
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
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Space.l)
                .padding(top = Space.l, bottom = Space.xxl),
            verticalArrangement = Arrangement.spacedBy(20.dp)
        ) {
            if (editor.isBlockedByRunning) {
                InlineNotice(
                    text = L10n.string("channelEdit.busy.title", locale),
                    detail = L10n.string("channelEdit.busy.detail", locale),
                    kind = InlineNoticeKind.WARNING
                )
            } else if (deleteError != null) {
                val err = deleteError!!
                InlineNotice(
                    text = L10n.string(err.messageKey, locale),
                    detail = if (err.isBusy) L10n.string("channelEdit.delete.busy", locale) else err.detailText,
                    kind = InlineNoticeKind.ERROR
                )
            } else if (editor.saveError != null) {
                val err = editor.saveError!!
                InlineNotice(
                    text = L10n.string(err.messageKey, locale),
                    detail = err.detailText,
                    kind = InlineNoticeKind.ERROR
                )
            }

            FormField(title = L10n.string("channelEdit.name", locale)) {
                FieldBox {
                    BasicTextField(
                        value = editor.draft.name,
                        onValueChange = { editor.draft = editor.draft.copy(name = it) },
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
                        value = editor.draft.prompt,
                        onValueChange = { editor.draft = editor.draft.copy(prompt = it) },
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
                        value = editor.draft.tone,
                        onValueChange = { editor.draft = editor.draft.copy(tone = it) },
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
                        text = connectorSummaryText,
                        isPlaceholder = selectedSkillNames.isEmpty(),
                        onClick = { showsConnectorPicker = true }
                    )
                    val selectedSkills = remember(editor.draft.collectorSkillIDs, env.channels.collectorSkills, channel.collectorSkills) {
                        val pool = env.channels.collectorSkills.ifEmpty { channel.collectorSkills }
                        pool.filter { editor.draft.collectorSkillIDs.contains(it.id) }
                    }
                    ConnectorIconStack(skills = selectedSkills)
                    UnconfiguredConnectorRows(
                        connectors = unconfiguredConnectors,
                        onOpenConnector = { connectorID -> connectorDetailID = connectorID }
                    )
                    if (editor.draft.collectorSkillIDs.isEmpty() && channel.collectorSkillIDs.isNotEmpty()) {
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
                    schedule = editor.draft.schedule,
                    onScheduleChange = { editor.draft = editor.draft.copy(schedule = it) }
                )
            }

            FormField(title = L10n.string("channelEdit.color", locale)) {
                ChannelColorRow(
                    selection = env.channelColors.effectiveIndex(channel.id),
                    onSelectionChange = { newValue ->
                        env.channelColors.setColorIndex(newValue, channel.id)
                        editor.currentColorIndex = newValue
                    }
                )
            }
        }
    }

    if (showsConnectorPicker) {
        CollectorSkillPicker(
            skills = env.channels.collectorSkills,
            selection = editor.draft.collectorSkillIDs,
            onSelectionChange = { editor.draft = editor.draft.copy(collectorSkillIDs = it) },
            onDismiss = { showsConnectorPicker = false }
        )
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
                saveChannel()
            },
            onCancel = { showsCredentialConfirm = false }
        )
    }

    if (showsDeleteConfirm) {
        AlertDialog(
            onDismissRequest = { showsDeleteConfirm = false },
            containerColor = Palette.canvas,
            title = { Text(L10n.string("channelEdit.delete.confirm.title", locale), style = TypeFace.heading(16f), color = Palette.ink) },
            text = { Text(L10n.string("channelEdit.delete.confirm.message", locale), style = TypeFace.body(13.5f), color = Palette.inkSecondary) },
            confirmButton = {
                TextButton(onClick = {
                    showsDeleteConfirm = false
                    if (!isDeleting) {
                        isDeleting = true
                        deleteError = null
                        scope.launch {
                            val ok = env.channels.delete(channel.id)
                            isDeleting = false
                            if (ok) {
                                onBack()
                            } else {
                                deleteError = env.channels.createError
                            }
                        }
                    }
                }) {
                    Text(
                        text = L10n.string("channelEdit.delete.confirm.action", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.failedForeground
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { showsDeleteConfirm = false }) {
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
fun FormField(
    title: String,
    content: @Composable () -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
        Text(
            text = title,
            style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
            color = Palette.inkTertiary
        )
        content()
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScheduleEditor(
    schedule: Schedule,
    onScheduleChange: (Schedule) -> Unit
) {
    val locale = LocalAppLocale.current
    var showsTimePicker by remember { mutableStateOf(false) }

    val initialTime = remember(schedule) { schedule.configuredTimes.firstOrNull() ?: "08:00" }
    var draftTime by remember { mutableStateOf(initialTime) }
    var selectedWeekdays by remember {
        mutableStateOf(schedule.weekdays(at = initialTime).map { it.key }.toSet())
    }

    val summary = remember(selectedWeekdays, draftTime, locale) {
        val weekdays = Schedule.weekdays.filter { selectedWeekdays.contains(it.key) }
        if (weekdays.isEmpty()) {
            L10n.string("schedule.notSet", locale)
        } else {
            val names = weekdays.joinToString(" ") { L10n.string(it.shortKey, locale) }
            "$names  $draftTime"
        }
    }

    SelectorRow(
        text = summary,
        isPlaceholder = selectedWeekdays.isEmpty(),
        onClick = { showsTimePicker = true }
    )

    if (showsTimePicker) {
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        val parts = draftTime.split(":")
        val initHour = (parts.getOrNull(0)?.toIntOrNull() ?: 8).coerceIn(0, 23)
        val initMinute = (parts.getOrNull(1)?.toIntOrNull() ?: 0).coerceIn(0, 59)
        var pickedHour by remember { mutableStateOf(initHour) }
        var pickedMinute by remember { mutableStateOf(initMinute) }

        LaunchedEffect(pickedHour, pickedMinute) {
            val formatted = String.format(Locale.US, "%02d:%02d", pickedHour, pickedMinute)
            if (formatted != draftTime) {
                draftTime = formatted
                val active = Schedule.weekdays.filter { selectedWeekdays.contains(it.key) }
                if (active.isNotEmpty()) {
                    onScheduleChange(schedule.withTimeSet(formatted, active))
                }
            }
        }

        ModalBottomSheet(
            onDismissRequest = { showsTimePicker = false },
            sheetState = sheetState,
            containerColor = Palette.canvas
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(bottom = Space.xxl),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(Space.l)
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Space.xl, vertical = Space.xs),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Spacer(modifier = Modifier.width(48.dp))
                    Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                        NavTitle(text = L10n.string("channelEdit.schedule", locale))
                    }
                    TextButton(onClick = { showsTimePicker = false }) {
                        Text(
                            text = L10n.string("common.done", locale),
                            style = TypeFace.heading(15f),
                            color = Palette.accent
                        )
                    }
                }

                WheelTimePicker(
                    initialHour = initHour,
                    initialMinute = initMinute,
                    onTimeSelected = { h, m ->
                        pickedHour = h
                        pickedMinute = m
                    }
                )

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Space.xl),
                    horizontalArrangement = Arrangement.spacedBy(Space.xs)
                ) {
                    Schedule.weekdays.forEach { weekday ->
                        val isOn = selectedWeekdays.contains(weekday.key)
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(Radius.small))
                                .background(if (isOn) Palette.ink else Palette.surface)
                                .then(
                                    if (!isOn) Modifier.border(1.dp, Palette.line, RoundedCornerShape(Radius.small))
                                    else Modifier
                                )
                                .clickable {
                                    if (isOn) {
                                        selectedWeekdays = selectedWeekdays - weekday.key
                                        onScheduleChange(schedule.withRemovedTime(draftTime, weekday))
                                    } else {
                                        selectedWeekdays = selectedWeekdays + weekday.key
                                        onScheduleChange(schedule.withTimeSet(draftTime, listOf(weekday)))
                                    }
                                }
                                .padding(vertical = Space.s),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = L10n.string(weekday.shortKey, locale),
                                style = TypeFace.label(13f),
                                color = if (isOn) Palette.canvas else Palette.inkSecondary
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WheelTimePicker(
    initialHour: Int,
    initialMinute: Int,
    onTimeSelected: (Int, Int) -> Unit
) {
    var hour by remember { mutableStateOf(initialHour) }
    var minute by remember { mutableStateOf(initialMinute) }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = Space.xl)
            .height(180.dp),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(36.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Palette.paper.copy(alpha = 0.7f))
        )

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically
        ) {
            WheelColumn(
                count = 24,
                initialIndex = initialHour,
                onSelected = {
                    hour = it
                    onTimeSelected(hour, minute)
                },
                modifier = Modifier.width(88.dp)
            )
            Text(
                text = ":",
                style = TypeFace.heading(22f),
                color = Palette.ink,
                modifier = Modifier.padding(horizontal = Space.s)
            )
            WheelColumn(
                count = 60,
                initialIndex = initialMinute,
                onSelected = {
                    minute = it
                    onTimeSelected(hour, minute)
                },
                modifier = Modifier.width(88.dp)
            )
        }
    }
}

@Composable
private fun WheelColumn(
    count: Int,
    initialIndex: Int,
    onSelected: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val itemHeight = 36.dp
    val listState = rememberLazyListState(initialFirstVisibleItemIndex = initialIndex.coerceIn(0, count - 1))
    val flingBehavior = rememberSnapFlingBehavior(lazyListState = listState)
    val centerIndex by remember {
        derivedStateOf {
            val info = listState.layoutInfo
            val viewportCenter = (info.viewportStartOffset + info.viewportEndOffset) / 2
            info.visibleItemsInfo.minByOrNull { item ->
                kotlin.math.abs((item.offset + item.size / 2) - viewportCenter)
            }?.index ?: listState.firstVisibleItemIndex
        }
    }

    LaunchedEffect(centerIndex) {
        onSelected(centerIndex.coerceIn(0, count - 1))
    }

    LazyColumn(
        state = listState,
        flingBehavior = flingBehavior,
        contentPadding = PaddingValues(vertical = 72.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier.height(180.dp)
    ) {
        items(count) { index ->
            val isSelected = index == centerIndex
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(itemHeight),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = String.format(Locale.US, "%02d", index),
                    style = TypeFace.condensed(
                        size = if (isSelected) 22f else 18f,
                        weight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal
                    ),
                    color = Palette.ink,
                    modifier = Modifier.alpha(if (isSelected) 1f else 0.35f)
                )
            }
        }
    }
}
