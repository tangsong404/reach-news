package com.tangsong404.reachnews.features.briefs

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.FilterList
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.R
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.design.BrandMark
import com.tangsong404.reachnews.design.ChannelDot
import com.tangsong404.reachnews.design.DayRule
import com.tangsong404.reachnews.design.LoadingLine
import com.tangsong404.reachnews.design.MessageStateKind
import com.tangsong404.reachnews.design.MessageStateView
import com.tangsong404.reachnews.design.MetaLine
import com.tangsong404.reachnews.design.NavCircleButton
import com.tangsong404.reachnews.design.NavTitle
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.BriefFeed
import com.tangsong404.reachnews.domain.BriefRelativeTime
import com.tangsong404.reachnews.domain.DisplayTime
import com.tangsong404.reachnews.domain.FeedFilter
import com.tangsong404.reachnews.domain.FeedTimeFilter
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.state.BriefFeedStore
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BriefFeedView(
    store: BriefFeedStore,
    onSelectBrief: (Brief) -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    var showFilter by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        store.loadIfNeeded()
        while (true) {
            delay(60_000L)
            store.pollCursor()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Palette.canvas)
            .statusBarsPadding()
    ) {
        // Editorial top bar matching video: BrandMark + "Reach News" on left, circular Filter button on right
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = Space.xl)
                .padding(top = Space.m, bottom = Space.xs),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Space.s),
                modifier = Modifier.weight(1f)
            ) {
                BrandMark(drawableRes = R.drawable.logo_mark_ink, size = 28.dp)
                Text(
                    text = "Reach News",
                    style = TypeFace.display(24f),
                    color = Palette.ink
                )
            }

            Box {
                NavCircleButton(
                    icon = Icons.Default.FilterList,
                    label = L10n.string("feed.filter.button", locale),
                    onClick = { showFilter = true }
                )
                if (store.filter.activeDimensionCount > 0) {
                    Box(
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .size(16.dp)
                            .clip(CircleShape)
                            .background(Palette.ink),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = store.filter.activeDimensionCount.toString(),
                            style = TypeFace.condensed(9f, weight = FontWeight.Bold),
                            color = Palette.canvas
                        )
                    }
                }
            }
        }

        // Full-width search bar
        SearchRow(store = store)

        // Active filter chips
        if (store.filter.isActive) {
            ActiveFilterSummary(store = store)
        }

        // Content body
        when {
            store.isLoadingFirstPage -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    LoadingLine(text = L10n.string("feed.loading", locale))
                }
            }
            store.error != null && store.briefs.isEmpty() -> {
                val error = store.error!!
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    MessageStateView(
                        title = L10n.string(error.messageKey, locale),
                        message = if (error.isOffline) L10n.string("error.offline.detail", locale) else error.detailText,
                        kind = MessageStateKind.Error(error),
                        actionTitle = L10n.string("common.retry", locale),
                        onAction = { scope.launch { store.refresh() } }
                    )
                }
            }
            store.isEmpty -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    MessageStateView(
                        title = L10n.string("feed.empty.title", locale),
                        message = L10n.string("feed.empty.message", locale),
                        kind = MessageStateKind.Empty
                    )
                }
            }
            store.hasNoResults -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    MessageStateView(
                        title = L10n.string("feed.noResults.title", locale),
                        message = L10n.string("feed.noResults.message", locale),
                        kind = MessageStateKind.Empty,
                        actionTitle = L10n.string("common.clearFilters", locale),
                        onAction = {
                            store.searchText = ""
                            store.filter = FeedFilter()
                        }
                    )
                }
            }
            else -> {
                PullToRefreshBox(
                    isRefreshing = store.isRefreshing,
                    onRefresh = { scope.launch { store.refresh() } },
                    modifier = Modifier.fillMaxSize()
                ) {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(bottom = 112.dp)
                    ) {
                        items(store.visibleBriefs, key = { it.id }) { brief ->
                            LaunchedEffect(brief.id) {
                                store.loadMoreIfNeeded(brief)
                            }
                            BriefRow(
                                brief = brief,
                                channelName = store.displayName(brief, locale),
                                isNew = store.isNew(brief),
                                colorIndex = env.channelColors.colorIndex(brief.channelID),
                                onClick = { onSelectBrief(brief) },
                                modifier = Modifier.padding(horizontal = Space.xl)
                            )
                        }

                        if (store.isLoadingMore) {
                            item(key = "loading-more") {
                                LoadingLine(text = L10n.string("feed.loadingMore", locale))
                            }
                        } else if (!store.hasMore && store.briefs.isNotEmpty()) {
                            item(key = "end-of-feed") {
                                Text(
                                    text = L10n.string("feed.endOfFeed", locale),
                                    style = TypeFace.body(11.5f),
                                    color = Palette.inkTertiary,
                                    textAlign = TextAlign.Center,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = Space.l)
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (showFilter) {
        FeedFilterSheet(
            store = store,
            onDismiss = { showFilter = false }
        )
    }
}

@Composable
private fun SearchRow(store: BriefFeedStore) {
    val locale = LocalAppLocale.current

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = Space.xl, vertical = Space.m)
            .clip(RoundedCornerShape(12.dp))
            .background(Palette.surface)
            .border(0.5.dp, Palette.line, RoundedCornerShape(12.dp))
            .padding(horizontal = 13.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        Icon(
            imageVector = Icons.Default.Search,
            contentDescription = null,
            tint = Palette.inkTertiary,
            modifier = Modifier.size(16.dp)
        )
        BasicTextField(
            value = store.searchText,
            onValueChange = { store.searchText = it },
            singleLine = true,
            textStyle = TypeFace.body(14f).copy(color = Palette.ink),
            cursorBrush = SolidColor(Palette.ink),
            modifier = Modifier.weight(1f),
            decorationBox = { innerTextField ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (store.searchText.isEmpty()) {
                        Text(
                            text = L10n.string("feed.search.placeholder", locale),
                            style = TypeFace.body(14f),
                            color = Palette.inkTertiary
                        )
                    }
                    innerTextField()
                }
            }
        )
        if (store.searchText.isNotEmpty()) {
            Icon(
                imageVector = Icons.Default.Close,
                contentDescription = L10n.string("feed.search.clear", locale),
                tint = Palette.inkTertiary,
                modifier = Modifier
                    .size(16.dp)
                    .clickable { store.searchText = "" }
            )
        }
    }
}

@Composable
private fun ActiveFilterSummary(store: BriefFeedStore) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = Space.l)
            .padding(bottom = Space.s),
        horizontalArrangement = Arrangement.spacedBy(Space.xs)
    ) {
        if (store.filter.time != FeedTimeFilter.ALL) {
            ActiveFilterChip(
                title = L10n.string(store.filter.time.labelKey, locale),
                channelID = null,
                colorIndex = null,
                onRemove = {
                    store.filter = store.filter.copy(
                        time = FeedTimeFilter.ALL,
                        startDate = null,
                        endDate = null
                    )
                }
            )
        }
        store.filter.channelIDs.sorted().forEach { channelID ->
            ActiveFilterChip(
                title = store.channelName(channelID, locale),
                channelID = channelID,
                colorIndex = env.channelColors.colorIndex(channelID),
                onRemove = {
                    store.filter = store.filter.copy(
                        channelIDs = store.filter.channelIDs - channelID
                    )
                }
            )
        }
    }
}

@Composable
private fun ActiveFilterChip(
    title: String,
    channelID: String?,
    colorIndex: Int?,
    onRemove: () -> Unit
) {
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(7.dp))
            .background(Palette.chip)
            .padding(horizontal = 9.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        if (channelID != null) {
            ChannelDot(channelID = channelID, diameter = 6.dp, colorIndex = colorIndex)
        }
        Text(
            text = title,
            style = TypeFace.label(11f),
            color = Palette.inkSecondary
        )
        Icon(
            imageVector = Icons.Default.Close,
            contentDescription = null,
            tint = Palette.inkTertiary,
            modifier = Modifier
                .size(12.dp)
                .clickable(onClick = onRemove)
        )
    }
}

@Composable
fun BriefRow(
    brief: Brief,
    channelName: String,
    isNew: Boolean,
    colorIndex: Int?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val locale = LocalAppLocale.current

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 13.dp),
            verticalArrangement = Arrangement.spacedBy(Space.xs)
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Space.xs)
            ) {
                Text(
                    text = brief.title,
                    style = TypeFace.heading(14.5f),
                    color = Palette.ink,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (isNew) {
                    Text(
                        text = L10n.string("feed.new", locale),
                        style = TypeFace.condensed(9f, weight = FontWeight.Bold),
                        color = Palette.canvas,
                        modifier = Modifier
                            .clip(RoundedCornerShape(3.dp))
                            .background(Palette.ink)
                            .padding(horizontal = 4.dp, vertical = 1.5.dp)
                    )
                }
            }

            brief.displaySummary?.let { summary ->
                Text(
                    text = summary,
                    style = TypeFace.body(12.5f),
                    color = Palette.inkTertiary,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(7.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                ChannelDot(channelID = brief.channelID, colorIndex = colorIndex)
                Text(
                    text = channelName,
                    style = TypeFace.label(11.5f),
                    color = Palette.inkSecondary
                )
                Spacer(modifier = Modifier.weight(1f))
                MetaLine(text = BriefRelativeTime.string(brief.createdAt, Instant.now(), locale))
            }
        }
        HorizontalDivider(thickness = 1.dp, color = Palette.line)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FeedFilterSheet(
    store: BriefFeedStore,
    onDismiss: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    var draft by remember { mutableStateOf(store.filter) }
    var customStart by remember { mutableStateOf(store.filter.startDate ?: LocalDate.now()) }
    var customEnd by remember { mutableStateOf(store.filter.endDate ?: LocalDate.now()) }
    var isApplying by remember { mutableStateOf(false) }

    var pickingStartDate by remember { mutableStateOf(false) }
    var pickingEndDate by remember { mutableStateOf(false) }

    val effectiveDraft = remember(draft, customStart, customEnd) {
        if (draft.time == FeedTimeFilter.CUSTOM) {
            draft.copy(startDate = customStart, endDate = customEnd)
        } else {
            draft
        }
    }
    val previewCount = remember(store.briefs, store.searchText, effectiveDraft) {
        BriefFeed.filtered(store.briefs, query = store.searchText, filter = effectiveDraft).size
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Palette.canvas
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = Space.xxl)
        ) {
            // Toolbar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Space.m, vertical = Space.xs),
                verticalAlignment = Alignment.CenterVertically
            ) {
                TextButton(onClick = {
                    draft = FeedFilter()
                    customStart = LocalDate.now()
                    customEnd = LocalDate.now()
                }) {
                    Text(
                        text = L10n.string("filter.reset", locale),
                        style = TypeFace.body(15f),
                        color = Palette.inkSecondary
                    )
                }
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    NavTitle(text = L10n.string("feed.filter.button", locale))
                }
                TextButton(
                    enabled = !isApplying,
                    onClick = {
                        isApplying = true
                        store.filter = effectiveDraft
                        onDismiss()
                        scope.launch {
                            store.loadUntilCoveringFilter()
                            isApplying = false
                        }
                    }
                ) {
                    if (isApplying) {
                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                    } else {
                        Text(
                            text = L10n.string("filter.apply.short", locale),
                            style = TypeFace.heading(15f),
                            color = Palette.ink
                        )
                    }
                }
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Space.xl, vertical = Space.s)
            ) {
                Text(
                    text = L10n.format("filter.resultCount", locale, previewCount),
                    style = TypeFace.footnote,
                    color = Palette.inkTertiary,
                    modifier = Modifier.padding(bottom = Space.s)
                )

                Text(
                    text = L10n.string("filter.time.heading", locale),
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary,
                    modifier = Modifier.padding(bottom = Space.s)
                )

                FeedTimeFilter.entries.forEach { option ->
                    FilterOptionRow(
                        title = L10n.string(option.labelKey, locale),
                        isOn = draft.time == option,
                        channelID = null,
                        colorIndex = null,
                        onClick = { draft = draft.copy(time = option) }
                    )
                }

                if (draft.time == FeedTimeFilter.CUSTOM) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = Space.m)
                            .clip(RoundedCornerShape(10.dp))
                            .background(Palette.field)
                            .padding(horizontal = Space.m, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Space.m)
                    ) {
                        DatePickField(
                            label = L10n.string("filter.custom.start", locale),
                            date = customStart,
                            onClick = { pickingStartDate = true },
                            modifier = Modifier.weight(1f)
                        )
                        Text("–", style = TypeFace.body(12f), color = Palette.inkTertiary)
                        DatePickField(
                            label = L10n.string("filter.custom.end", locale),
                            date = customEnd,
                            onClick = { pickingEndDate = true },
                            modifier = Modifier.weight(1f)
                        )
                    }
                }

                Text(
                    text = L10n.string("filter.channel.heading", locale),
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary,
                    modifier = Modifier.padding(top = Space.xl, bottom = Space.s)
                )

                if (store.allChannels.isEmpty()) {
                    Text(
                        text = L10n.string("filter.channel.none", locale),
                        style = TypeFace.body(12.5f),
                        color = Palette.inkTertiary,
                        modifier = Modifier.padding(vertical = Space.s)
                    )
                } else {
                    store.allChannels.forEach { channel ->
                        val isSelected = draft.channelIDs.contains(channel.id)
                        FilterOptionRow(
                            title = channel.name,
                            isOn = isSelected,
                            channelID = channel.id,
                            colorIndex = env.channelColors.colorIndex(channel.id),
                            onClick = {
                                val next = if (isSelected) draft.channelIDs - channel.id else draft.channelIDs + channel.id
                                draft = draft.copy(channelIDs = next)
                            }
                        )
                    }
                }
            }
        }
    }

    if (pickingStartDate) {
        val state = rememberDatePickerState(
            initialSelectedDateMillis = customStart.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        )
        DatePickerDialog(
            onDismissRequest = { pickingStartDate = false },
            confirmButton = {
                TextButton(onClick = {
                    state.selectedDateMillis?.let { millis ->
                        customStart = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()
                    }
                    pickingStartDate = false
                }) { Text(L10n.string("common.ok", locale)) }
            },
            dismissButton = {
                TextButton(onClick = { pickingStartDate = false }) { Text(L10n.string("common.cancel", locale)) }
            }
        ) {
            DatePicker(state = state)
        }
    }

    if (pickingEndDate) {
        val state = rememberDatePickerState(
            initialSelectedDateMillis = customEnd.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        )
        DatePickerDialog(
            onDismissRequest = { pickingEndDate = false },
            confirmButton = {
                TextButton(onClick = {
                    state.selectedDateMillis?.let { millis ->
                        customEnd = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()
                    }
                    pickingEndDate = false
                }) { Text(L10n.string("common.ok", locale)) }
            },
            dismissButton = {
                TextButton(onClick = { pickingEndDate = false }) { Text(L10n.string("common.cancel", locale)) }
            }
        ) {
            DatePicker(state = state)
        }
    }
}

@Composable
private fun FilterOptionRow(
    title: String,
    isOn: Boolean,
    channelID: String?,
    colorIndex: Int?,
    onClick: () -> Unit
) {
    Column(modifier = Modifier.fillMaxWidth().clickable(onClick = onClick)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Space.s)
        ) {
            if (channelID != null) {
                ChannelDot(channelID = channelID, colorIndex = colorIndex)
            }
            Text(
                text = title,
                style = TypeFace.body(14f),
                color = Palette.ink,
                modifier = Modifier.weight(1f)
            )
            Box(
                modifier = Modifier
                    .size(18.dp)
                    .clip(CircleShape)
                    .background(if (isOn) Palette.ink else androidx.compose.ui.graphics.Color.Transparent)
                    .border(1.4.dp, if (isOn) Palette.ink else Palette.lineStrong, CircleShape),
                contentAlignment = Alignment.Center
            ) {
                if (isOn) {
                    Icon(
                        imageVector = Icons.Default.Check,
                        contentDescription = null,
                        tint = Palette.canvas,
                        modifier = Modifier.size(11.dp)
                    )
                }
            }
        }
        HorizontalDivider(thickness = 1.dp, color = Palette.line)
    }
}

@Composable
private fun DatePickField(
    label: String,
    date: LocalDate,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(6.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 2.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(
            text = label,
            style = TypeFace.label(9.5f).copy(letterSpacing = 0.8.sp),
            color = Palette.inkTertiary
        )
        Text(
            text = date.toString(),
            style = TypeFace.condensed(13.5f, weight = FontWeight.SemiBold),
            color = Palette.ink
        )
    }
}
