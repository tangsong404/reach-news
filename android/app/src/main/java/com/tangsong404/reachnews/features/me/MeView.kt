package com.tangsong404.reachnews.features.me

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.BookmarkBorder
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.HelpOutline
import androidx.compose.material.icons.outlined.Link
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.TextFields
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.data.BaseURLDefaults
import com.tangsong404.reachnews.design.AppearanceMode
import com.tangsong404.reachnews.design.ChannelDot
import com.tangsong404.reachnews.design.DotSeparator
import com.tangsong404.reachnews.design.EditorialBackTopBar
import com.tangsong404.reachnews.design.MessageStateKind
import com.tangsong404.reachnews.design.MessageStateView
import com.tangsong404.reachnews.design.MetaLine
import com.tangsong404.reachnews.design.Palette
import com.tangsong404.reachnews.design.ReaderStyle
import com.tangsong404.reachnews.design.Space
import com.tangsong404.reachnews.design.ThemeTint
import com.tangsong404.reachnews.design.TypeFace
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.DisplayTime
import com.tangsong404.reachnews.domain.EmailCodeOutcome
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.domain.LanguagePreference
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

@Composable
fun MeView(
    onOpenSaved: () -> Unit,
    onOpenConnectors: () -> Unit,
    onOpenAppearance: () -> Unit,
    onOpenHelpAbout: () -> Unit,
    onOpenConnection: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val isZh = locale.language.equals("zh", ignoreCase = true)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Palette.canvas)
            .statusBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = Space.xl)
            .padding(top = Space.m, bottom = 112.dp),
        verticalArrangement = Arrangement.spacedBy(Space.xl)
    ) {
        Text(
            text = L10n.string("tab.me", locale),
            style = TypeFace.display(28f),
            color = Palette.ink
        )

        // Account section
        Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
            Text(
                text = if (isZh) "账号" else "Account",
                style = TypeFace.label(12f),
                color = Palette.inkSecondary
            )
            val cardShape = RoundedCornerShape(16.dp)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(cardShape)
                    .background(Palette.surface)
                    .border(0.5.dp, Palette.line, cardShape)
                    .clickable(onClick = onOpenConnection)
                    .padding(horizontal = Space.l, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Space.m)
            ) {
                Box(
                    modifier = Modifier
                        .size(44.dp)
                        .clip(CircleShape)
                        .background(Palette.chip),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Outlined.Person,
                        contentDescription = null,
                        tint = Palette.ink,
                        modifier = Modifier.size(22.dp)
                    )
                }
                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    Text(
                        text = env.session.profile?.name?.ifEmpty { null }
                            ?: env.session.session?.userName?.ifEmpty { null }
                            ?: "Reach News",
                        style = TypeFace.heading(16f),
                        color = Palette.ink,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = env.session.profile?.email?.ifEmpty { null }
                            ?: L10n.string("me.account.email.empty", locale),
                        style = TypeFace.body(12.5f),
                        color = Palette.inkSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    env.session.profile?.tier?.takeIf { it.isNotEmpty() }?.let { tier ->
                        Text(
                            text = tier,
                            style = TypeFace.condensed(10f, weight = FontWeight.SemiBold),
                            color = Palette.inkSecondary,
                            modifier = Modifier
                                .padding(top = 2.dp)
                                .clip(RoundedCornerShape(4.dp))
                                .background(Palette.chip)
                                .padding(horizontal = 6.dp, vertical = 1.dp)
                        )
                    }
                }
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    contentDescription = null,
                    tint = Palette.inkTertiary,
                    modifier = Modifier.size(16.dp)
                )
            }
        }

        // Settings section
        Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
            Text(
                text = if (isZh) "设置" else "Settings",
                style = TypeFace.label(12f),
                color = Palette.inkSecondary
            )
            val cardShape = RoundedCornerShape(16.dp)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(cardShape)
                    .background(Palette.surface)
                    .border(0.5.dp, Palette.line, cardShape)
            ) {
                MeRow(
                    icon = Icons.Outlined.BookmarkBorder,
                    title = L10n.string("me.saved", locale),
                    badge = env.saved.savedIDs.size.takeIf { it > 0 }?.toString(),
                    onClick = onOpenSaved
                )
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(start = 48.dp))
                MeRow(
                    icon = Icons.Outlined.Link,
                    title = L10n.string("me.connectors", locale),
                    modifier = Modifier.testTag("me_connectors"),
                    onClick = onOpenConnectors
                )
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(start = 48.dp))
                MeRow(
                    icon = Icons.Outlined.TextFields,
                    title = if (isZh) "外观与阅读" else "Appearance & Reading",
                    onClick = onOpenAppearance
                )
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(start = 48.dp))
                MeRow(
                    icon = Icons.Outlined.HelpOutline,
                    title = if (isZh) "帮助与关于" else "Help & About",
                    onClick = onOpenHelpAbout
                )
            }
        }
    }
}

@Composable
private fun MeRow(
    icon: ImageVector,
    title: String,
    badge: String? = null,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = Space.l, vertical = 15.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.m)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = Palette.ink,
            modifier = Modifier.size(20.dp)
        )
        Text(
            text = title,
            style = TypeFace.body(15f),
            color = Palette.ink,
            modifier = Modifier.weight(1f)
        )
        if (badge != null) {
            Text(
                text = badge,
                style = TypeFace.condensed(12.5f, weight = FontWeight.Medium),
                color = Palette.inkTertiary
            )
        }
        Icon(
            imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = Palette.inkTertiary,
            modifier = Modifier.size(16.dp)
        )
    }
}

// MARK: - 收藏列表

@Composable
fun SavedBriefsView(
    onSelectBrief: (Brief) -> Unit,
    onBack: () -> Unit
) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val savedBriefs = remember(env.feed.briefs, env.saved.savedIDs) {
        env.feed.briefs
            .filter { env.saved.savedIDs.contains(it.id) }
            .sortedByDescending { it.createdAt }
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("me.saved", locale),
                onBack = onBack
            )
        }
    ) { innerPadding ->
        if (savedBriefs.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding),
                contentAlignment = Alignment.Center
            ) {
                MessageStateView(
                    title = L10n.string("me.saved.empty.title", locale),
                    message = L10n.string("me.saved.empty.message", locale),
                    kind = MessageStateKind.Empty
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding),
                contentPadding = PaddingValues(horizontal = Space.l, vertical = Space.l),
                verticalArrangement = Arrangement.spacedBy(Space.s)
            ) {
                items(savedBriefs, key = { it.id }) { brief ->
                    val shape = RoundedCornerShape(16.dp)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(shape)
                            .background(Palette.surface)
                            .border(0.5.dp, Palette.line, shape)
                            .clickable { onSelectBrief(brief) }
                            .padding(horizontal = Space.l, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Space.m)
                    ) {
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(Space.xs)
                        ) {
                            Text(
                                text = brief.title,
                                style = TypeFace.heading(14.5f),
                                color = Palette.ink,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(7.dp)
                            ) {
                                ChannelDot(
                                    channelID = brief.channelID,
                                    colorIndex = env.channelColors.colorIndex(brief.channelID)
                                )
                                Text(
                                    text = env.feed.displayName(brief, locale),
                                    style = TypeFace.label(11f),
                                    color = Palette.inkSecondary
                                )
                                DotSeparator()
                                MetaLine(text = DisplayTime.monthDayTime(brief.createdAt, locale))
                            }
                        }
                        IconButton(onClick = { env.saved.toggle(brief.id) }) {
                            Icon(
                                imageVector = Icons.Outlined.DeleteOutline,
                                contentDescription = L10n.string("me.saved.remove", locale),
                                tint = Palette.inkTertiary
                            )
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 外观与阅读

@Composable
fun AppearanceView(onBack: () -> Unit) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val isZh = locale.language.equals("zh", ignoreCase = true)
    val currentLang = LanguagePreference.fromRaw(env.languagePreferenceRaw)
    val cardShape = RoundedCornerShape(16.dp)
    val systemDark = isSystemInDarkTheme()
    val isDark = when (env.appearanceMode) {
        AppearanceMode.SYSTEM -> systemDark
        AppearanceMode.LIGHT -> false
        AppearanceMode.DARK -> true
    }

    var modeMenuExpanded by remember { mutableStateOf(false) }
    var styleMenuExpanded by remember { mutableStateOf(false) }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = if (isZh) "外观与阅读" else "Appearance & Reading",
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
            // Display & Text
            Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                Text(
                    text = L10n.string("preferences.appearance.heading", locale),
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary
                )
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(cardShape)
                        .background(Palette.surface)
                        .border(0.5.dp, Palette.line, cardShape)
                ) {
                    // Appearance Mode (System / Light / Dark)
                    Box(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { modeMenuExpanded = true }
                                .padding(horizontal = Space.l, vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = L10n.string("preferences.appearanceMode", locale),
                                style = TypeFace.body(14.5f),
                                color = Palette.ink,
                                modifier = Modifier.weight(1f)
                            )
                            Text(
                                text = L10n.string(env.appearanceMode.labelKey, locale),
                                style = TypeFace.body(14f),
                                color = Palette.inkSecondary
                            )
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                contentDescription = null,
                                tint = Palette.inkTertiary,
                                modifier = Modifier.padding(start = 6.dp).size(16.dp)
                            )
                        }
                        DropdownMenu(
                            expanded = modeMenuExpanded,
                            onDismissRequest = { modeMenuExpanded = false },
                            containerColor = Palette.surface
                        ) {
                            AppearanceMode.entries.forEach { option ->
                                DropdownMenuItem(
                                    text = { Text(L10n.string(option.labelKey, locale), style = TypeFace.body(14f), color = Palette.ink) },
                                    trailingIcon = {
                                        if (env.appearanceMode == option) {
                                            Icon(Icons.Default.Check, contentDescription = null, tint = Palette.accent, modifier = Modifier.size(16.dp))
                                        }
                                    },
                                    onClick = {
                                        modeMenuExpanded = false
                                        env.updateAppearanceMode(option)
                                    }
                                )
                            }
                        }
                    }

                    HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))

                    // Reader Style (Editorial / Plain)
                    Box(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { styleMenuExpanded = true }
                                .padding(horizontal = Space.l, vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = L10n.string("preferences.style", locale),
                                style = TypeFace.body(14.5f),
                                color = Palette.ink,
                                modifier = Modifier.weight(1f)
                            )
                            Text(
                                text = L10n.string(env.readerStyle.labelKey, locale),
                                style = TypeFace.body(14f),
                                color = Palette.inkSecondary
                            )
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                contentDescription = null,
                                tint = Palette.inkTertiary,
                                modifier = Modifier.padding(start = 6.dp).size(16.dp)
                            )
                        }
                        DropdownMenu(
                            expanded = styleMenuExpanded,
                            onDismissRequest = { styleMenuExpanded = false },
                            containerColor = Palette.surface
                        ) {
                            ReaderStyle.entries.forEach { option ->
                                DropdownMenuItem(
                                    text = { Text(L10n.string(option.labelKey, locale), style = TypeFace.body(14f), color = Palette.ink) },
                                    trailingIcon = {
                                        if (env.readerStyle == option) {
                                            Icon(Icons.Default.Check, contentDescription = null, tint = Palette.accent, modifier = Modifier.size(16.dp))
                                        }
                                    },
                                    onClick = {
                                        styleMenuExpanded = false
                                        env.updateReaderStyle(option)
                                    }
                                )
                            }
                        }
                    }

                    HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))

                    // Text Size slider
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = Space.l, vertical = 14.dp),
                        verticalArrangement = Arrangement.spacedBy(Space.s)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = L10n.string("preferences.textSize", locale),
                                style = TypeFace.body(14.5f),
                                color = Palette.ink,
                                modifier = Modifier.weight(1f)
                            )
                            Text(
                                text = "${(env.textScale * 100).roundToInt()}%",
                                style = TypeFace.condensed(13f, weight = FontWeight.Medium),
                                color = Palette.inkSecondary
                            )
                        }
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Space.s)
                        ) {
                            Text("A", style = TypeFace.body(12f), color = Palette.inkSecondary)
                            Slider(
                                value = env.textScale,
                                onValueChange = { env.updateTextScale(it) },
                                valueRange = 0.90f..1.15f,
                                colors = SliderDefaults.colors(
                                    thumbColor = Palette.accent,
                                    activeTrackColor = Palette.accent,
                                    inactiveTrackColor = Palette.chip
                                ),
                                modifier = Modifier.weight(1f)
                            )
                            Text("A", style = TypeFace.heading(18f), color = Palette.ink)
                        }
                    }

                    HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))

                    // Theme Tint (Accent)
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = Space.l, vertical = 14.dp),
                        verticalArrangement = Arrangement.spacedBy(Space.m)
                    ) {
                        Text(
                            text = L10n.string("preferences.tint.heading", locale),
                            style = TypeFace.body(14.5f),
                            color = Palette.ink
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            ThemeTint.entries.forEach { tint ->
                                val selected = env.themeTint == tint
                                val swatchColor = tint.color(isDark)
                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
                                        .clip(CircleShape)
                                        .then(
                                            if (selected) {
                                                Modifier.border(2.dp, Palette.ink, CircleShape)
                                            } else {
                                                Modifier
                                            }
                                        )
                                        .clickable { env.updateThemeTint(tint) },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(24.dp)
                                            .clip(CircleShape)
                                            .background(swatchColor)
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // Reading Preview
            Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                Text(
                    text = L10n.string("preferences.preview.heading", locale),
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary
                )
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(cardShape)
                        .background(Palette.surface)
                        .border(0.5.dp, Palette.line, cardShape)
                        .padding(horizontal = Space.l, vertical = 14.dp)
                ) {
                    Text(
                        text = L10n.string("preferences.preview.body", locale),
                        style = TypeFace.body(15f),
                        color = Palette.ink
                    )
                }
            }

            // Language
            Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                Text(
                    text = L10n.string("preferences.language.heading", locale),
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary
                )
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(cardShape)
                        .background(Palette.surface)
                        .border(0.5.dp, Palette.line, cardShape)
                ) {
                    LanguagePreference.entries.forEachIndexed { index, option ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { env.updateLanguagePreference(option) }
                                .padding(horizontal = Space.l, vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = L10n.string(option.labelKey, locale),
                                style = TypeFace.body(14.5f),
                                color = Palette.ink,
                                modifier = Modifier.weight(1f)
                            )
                            if (currentLang == option) {
                                Icon(
                                    imageVector = Icons.Default.Check,
                                    contentDescription = null,
                                    tint = Palette.ink,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                        if (index < LanguagePreference.entries.lastIndex) {
                            HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 帮助与关于

@Composable
fun HelpAboutView(onBack: () -> Unit) {
    val locale = LocalAppLocale.current
    val isZh = locale.language.equals("zh", ignoreCase = true)
    var showingUpdates by remember { mutableStateOf(false) }
    val cardShape = RoundedCornerShape(16.dp)

    if (showingUpdates) {
        UpdateCheckView(onBack = { showingUpdates = false })
        return
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("me.help", locale),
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
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { showingUpdates = true }
                        .padding(horizontal = Space.l, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = L10n.string("updates.title", locale),
                        style = TypeFace.body(14.5f),
                        color = Palette.ink,
                        modifier = Modifier.weight(1f)
                    )
                    Icon(
                        imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                        contentDescription = null,
                        tint = Palette.inkTertiary,
                        modifier = Modifier.size(16.dp)
                    )
                }
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Space.l, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (isZh) "当前版本" else "Current Version",
                        style = TypeFace.body(14f),
                        color = Palette.inkSecondary
                    )
                    Spacer(modifier = Modifier.weight(1f))
                    Text("1.0.0", style = TypeFace.condensed(13.5f, weight = FontWeight.Medium), color = Palette.ink)
                }
                HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = Space.l, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "Build",
                        style = TypeFace.body(14f),
                        color = Palette.inkSecondary
                    )
                    Spacer(modifier = Modifier.weight(1f))
                    Text("1", style = TypeFace.condensed(13.5f, weight = FontWeight.Medium), color = Palette.ink)
                }
            }
        }
    }
}

@Composable
private fun UpdateCheckView(onBack: () -> Unit) {
    val locale = LocalAppLocale.current
    val cardShape = RoundedCornerShape(16.dp)
    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("updates.title", locale),
                onBack = onBack
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(horizontal = Space.l, vertical = Space.l)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(cardShape)
                    .background(Palette.surface)
                    .border(0.5.dp, Palette.line, cardShape)
                    .padding(Space.l),
                verticalArrangement = Arrangement.spacedBy(Space.xs)
            ) {
                Text(
                    text = L10n.string("updates.latest", locale),
                    style = TypeFace.heading(15f),
                    color = Palette.ink
                )
                Text(
                    text = "v1.0.0 (Build 1)",
                    style = TypeFace.body(13.5f),
                    color = Palette.inkSecondary
                )
            }
        }
    }
}

// MARK: - 连接信息 / 账号

@Composable
fun ConnectionInfoView(onBack: () -> Unit) {
    val env = LocalAppEnvironment.current
    val locale = LocalAppLocale.current
    val scope = rememberCoroutineScope()
    val session = env.session
    val context = LocalContext.current
    val cardShape = RoundedCornerShape(16.dp)
    var showsSignOutConfirm by remember { mutableStateOf(false) }
    var showsNicknameDialog by remember { mutableStateOf(false) }
    var nicknameDraft by remember { mutableStateOf("") }
    var showsPasswordDialog by remember { mutableStateOf(false) }
    var currentPw by remember { mutableStateOf("") }
    var newPw by remember { mutableStateOf("") }
    var confirmPw by remember { mutableStateOf("") }
    var emailCode by remember { mutableStateOf("") }
    var pwError by remember { mutableStateOf<String?>(null) }
    var savingPw by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        session.refreshProfile()
    }

    Scaffold(
        containerColor = Palette.canvas,
        topBar = {
            EditorialBackTopBar(
                title = L10n.string("account.title", locale),
                onBack = onBack
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(horizontal = Space.l, vertical = Space.l),
            verticalArrangement = Arrangement.spacedBy(Space.xl)
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                Text(
                    text = L10n.string("account.profile.heading", locale),
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary
                )
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(cardShape)
                        .background(Palette.surface)
                        .border(0.5.dp, Palette.line, cardShape)
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                nicknameDraft = session.profile?.name?.ifEmpty { null }
                                    ?: session.session?.userName.orEmpty()
                                showsNicknameDialog = true
                            }
                            .padding(horizontal = Space.l, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = L10n.string("account.nickname.label", locale),
                            style = TypeFace.body(13.5f),
                            color = Palette.inkSecondary
                        )
                        Spacer(modifier = Modifier.weight(1f))
                        Text(
                            text = session.profile?.name?.ifEmpty { null } ?: session.session?.userName.orEmpty(),
                            style = TypeFace.body(13.5f),
                            color = Palette.ink
                        )
                        Icon(
                            imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                            contentDescription = null,
                            tint = Palette.inkTertiary,
                            modifier = Modifier.padding(start = 6.dp).size(16.dp)
                        )
                    }
                    HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = Space.l, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = L10n.string("account.email.label", locale),
                            style = TypeFace.body(13.5f),
                            color = Palette.inkSecondary
                        )
                        Spacer(modifier = Modifier.weight(1f))
                        Text(
                            text = session.profile?.email?.ifEmpty { null }
                                ?: L10n.string("me.account.email.empty", locale),
                            style = TypeFace.body(13.5f),
                            color = Palette.ink
                        )
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                Text(
                    text = L10n.string("account.security.heading", locale),
                    style = TypeFace.label(11f).copy(letterSpacing = 1.sp),
                    color = Palette.inkTertiary
                )
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(cardShape)
                        .background(Palette.surface)
                        .border(0.5.dp, Palette.line, cardShape)
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                currentPw = ""
                                newPw = ""
                                confirmPw = ""
                                emailCode = ""
                                pwError = null
                                showsPasswordDialog = true
                            }
                            .padding(horizontal = Space.l, vertical = 14.dp)
                    ) {
                        Text(
                            text = L10n.string("account.password.change", locale),
                            style = TypeFace.body(14f),
                            color = Palette.ink
                        )
                    }
                    HorizontalDivider(thickness = 0.5.dp, color = Palette.line, modifier = Modifier.padding(horizontal = Space.l))
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { showsSignOutConfirm = true }
                            .padding(horizontal = Space.l, vertical = 14.dp)
                    ) {
                        Text(
                            text = L10n.string("connection.signOut", locale),
                            style = TypeFace.body(14f),
                            color = Palette.failedForeground
                        )
                    }
                }
            }
        }
    }

    if (showsNicknameDialog) {
        AlertDialog(
            onDismissRequest = { showsNicknameDialog = false },
            containerColor = Palette.canvas,
            title = { Text(L10n.string("account.nickname.edit", locale), style = TypeFace.heading(16f), color = Palette.ink) },
            text = {
                OutlinedTextField(
                    value = nicknameDraft,
                    onValueChange = { nicknameDraft = it },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                TextButton(
                    enabled = nicknameDraft.trim().isNotEmpty(),
                    onClick = {
                        val trimmed = nicknameDraft.trim()
                        showsNicknameDialog = false
                        scope.launch { session.updateNickname(trimmed) }
                    }
                ) {
                    Text(L10n.string("common.save", locale), style = TypeFace.heading(14f), color = Palette.ink)
                }
            },
            dismissButton = {
                TextButton(onClick = { showsNicknameDialog = false }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }

    if (showsPasswordDialog) {
        AlertDialog(
            onDismissRequest = { if (!savingPw) showsPasswordDialog = false },
            containerColor = Palette.canvas,
            title = { Text(L10n.string("account.password.change", locale), style = TypeFace.heading(16f), color = Palette.ink) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(Space.s)) {
                    OutlinedTextField(
                        value = currentPw,
                        onValueChange = { currentPw = it },
                        placeholder = { Text(L10n.string("account.password.current", locale)) },
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = newPw,
                        onValueChange = { newPw = it },
                        placeholder = { Text(L10n.string("account.password.new", locale)) },
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = confirmPw,
                        onValueChange = { confirmPw = it },
                        placeholder = { Text(L10n.string("account.password.confirm", locale)) },
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    val email = session.profile?.email.orEmpty()
                    if (email.isNotEmpty()) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Space.s)) {
                            OutlinedTextField(
                                value = emailCode,
                                onValueChange = { emailCode = it },
                                placeholder = { Text(L10n.string("register.emailCode.label", locale)) },
                                singleLine = true,
                                modifier = Modifier.weight(1f)
                            )
                            TextButton(onClick = {
                                scope.launch {
                                    when (val outcome = session.requestEmailCode(email, purpose = "password_reset")) {
                                        is EmailCodeOutcome.Sent -> Toast.makeText(context, L10n.string("register.emailCode.sent", locale), Toast.LENGTH_SHORT).show()
                                        is EmailCodeOutcome.Rejected -> pwError = outcome.failure.message.ifEmpty { L10n.string("register.error.unknown", locale) }
                                    }
                                }
                            }) {
                                Text(L10n.string("register.emailCode.send", locale), style = TypeFace.label(12f), color = Palette.ink)
                            }
                        }
                    }
                    pwError?.let { err ->
                        Text(err, style = TypeFace.body(12f), color = Palette.failedForeground)
                    }
                }
            },
            confirmButton = {
                TextButton(
                    enabled = !savingPw && currentPw.isNotEmpty() && newPw.length >= 6 && newPw == confirmPw,
                    onClick = {
                        savingPw = true
                        pwError = null
                        scope.launch {
                            val err = session.changePassword(currentPw, newPw, confirmPw, emailCode)
                            savingPw = false
                            if (err == null) {
                                showsPasswordDialog = false
                                Toast.makeText(context, L10n.string("account.password.changed", locale), Toast.LENGTH_SHORT).show()
                            } else {
                                pwError = L10n.string(err.messageKey, locale)
                            }
                        }
                    }
                ) {
                    Text(L10n.string("common.save", locale), style = TypeFace.heading(14f), color = Palette.ink)
                }
            },
            dismissButton = {
                TextButton(enabled = !savingPw, onClick = { showsPasswordDialog = false }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }

    if (showsSignOutConfirm) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { showsSignOutConfirm = false },
            containerColor = Palette.canvas,
            title = {
                Text(
                    text = L10n.string("account.signout.confirm.title", locale),
                    style = TypeFace.heading(16f),
                    color = Palette.ink
                )
            },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = {
                    showsSignOutConfirm = false
                    scope.launch { session.signOut() }
                }) {
                    Text(
                        text = L10n.string("connection.signOut", locale),
                        style = TypeFace.heading(14f),
                        color = Palette.failedForeground
                    )
                }
            },
            dismissButton = {
                androidx.compose.material3.TextButton(onClick = { showsSignOutConfirm = false }) {
                    Text(L10n.string("common.cancel", locale), style = TypeFace.body(14f), color = Palette.inkSecondary)
                }
            }
        )
    }
}
