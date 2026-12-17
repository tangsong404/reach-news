package com.tangsong404.reachnews.design

import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.outlined.Cancel
import androidx.compose.material.icons.outlined.Inbox
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.WarningAmber
import androidx.compose.material.icons.outlined.WifiOff
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.L10n

// MARK: - 频道标识点

@Composable
fun ChannelDot(
    channelID: String,
    diameter: Dp = 7.dp,
    colorIndex: Int? = null,
    modifier: Modifier = Modifier
) {
    val color = colorIndex?.let { ChannelTint.color(it) } ?: ChannelTint.fallbackColor(channelID)
    Box(
        modifier = modifier
            .size(diameter)
            .clip(CircleShape)
            .background(color)
    )
}

// MARK: - 点分隔符

@Composable
fun DotSeparator(modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .size(3.dp)
            .clip(CircleShape)
            .background(Palette.inkTertiary)
    )
}

// MARK: - 元信息行

@Composable
fun MetaLine(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        style = TypeFace.condensed(11.5f, weight = androidx.compose.ui.text.font.FontWeight.Medium),
        color = Palette.inkTertiary,
        modifier = modifier
    )
}

// MARK: - 日期分组标题

@Composable
fun DayRule(title: String, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        Text(
            text = title,
            style = TypeFace.label(11f).copy(letterSpacing = 1.1.sp),
            color = Palette.inkTertiary
        )
        HorizontalDivider(
            modifier = Modifier.weight(1f),
            thickness = 1.dp,
            color = Palette.line
        )
    }
}

// MARK: - 状态 chip

enum class StatusChipStyle {
    RUNNING,
    MISSED,
    FAILED,
    NEUTRAL;

    val background: Color
        get() = when (this) {
            RUNNING -> Palette.runningBackground
            MISSED -> Palette.missedBackground
            FAILED -> Palette.failedBackground
            NEUTRAL -> Palette.missedBackground
        }

    val foreground: Color
        get() = when (this) {
            RUNNING -> Palette.runningForeground
            MISSED -> Palette.missedForeground
            FAILED -> Palette.failedForeground
            NEUTRAL -> Palette.missedForeground
        }
}

@Composable
fun StatusChip(
    style: StatusChipStyle,
    text: String,
    modifier: Modifier = Modifier
) {
    Text(
        text = text,
        style = TypeFace.label(10f),
        color = style.foreground,
        modifier = modifier
            .clip(RoundedCornerShape(4.dp))
            .background(style.background)
            .padding(horizontal = Space.xs, vertical = 2.5.dp)
    )
}

// MARK: - 圆形导航按钮（匹配参考视频悬浮胶囊按钮）

@Composable
fun NavCircleButton(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier
            .size(38.dp)
            .shadow(4.dp, CircleShape, ambientColor = Palette.ink.copy(alpha = 0.08f), spotColor = Palette.ink.copy(alpha = 0.08f))
            .clip(CircleShape)
            .background(Palette.surface.copy(alpha = 0.94f))
            .border(0.5.dp, Palette.line, CircleShape)
            .clickable(onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = icon,
            contentDescription = label,
            tint = Palette.ink,
            modifier = Modifier.size(18.dp)
        )
    }
}

@Composable
fun GlassPillButton(
    text: String,
    enabled: Boolean = true,
    loading: Boolean = false,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier
            .height(38.dp)
            .shadow(4.dp, CircleShape, ambientColor = Palette.ink.copy(alpha = 0.08f), spotColor = Palette.ink.copy(alpha = 0.08f))
            .clip(CircleShape)
            .background(Palette.surface.copy(alpha = 0.94f))
            .border(0.5.dp, Palette.line, CircleShape)
            .clickable(enabled = enabled && !loading, onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center
    ) {
        if (loading) {
            CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = Palette.ink)
        } else {
            Text(
                text = text,
                style = TypeFace.heading(14.5f),
                color = if (enabled) Palette.ink else Palette.inkTertiary
            )
        }
    }
}

@Composable
fun EditorialBackTopBar(
    title: String,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    trailing: @Composable () -> Unit = {}
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(horizontal = Space.l, vertical = Space.s),
        verticalAlignment = Alignment.CenterVertically
    ) {
        NavCircleButton(
            icon = Icons.AutoMirrored.Filled.KeyboardArrowLeft,
            label = "Back",
            onClick = onBack
        )
        Box(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = Space.s),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = title,
                style = TypeFace.heading(16f),
                color = Palette.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(Space.s),
            verticalAlignment = Alignment.CenterVertically
        ) {
            trailing()
        }
    }
}

// MARK: - 主按钮

@Composable
fun PrimaryButton(
    title: String,
    enabled: Boolean = true,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    Button(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(11.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = Palette.ink,
            contentColor = Palette.canvas,
            disabledContainerColor = Palette.ink.copy(alpha = 0.5f),
            disabledContentColor = Palette.canvas
        ),
        contentPadding = PaddingValues(vertical = 14.dp),
        modifier = modifier.fillMaxWidth()
    ) {
        Text(
            text = title,
            style = TypeFace.heading(14f)
        )
    }
}

// MARK: - 空态 / 错误态

sealed class MessageStateKind {
    data object Empty : MessageStateKind()
    data class Error(val error: APIError) : MessageStateKind()
    data object Informational : MessageStateKind()
}

@Composable
fun MessageStateView(
    title: String,
    message: String? = null,
    kind: MessageStateKind = MessageStateKind.Informational,
    actionTitle: String? = null,
    onAction: (() -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val icon = when (kind) {
        MessageStateKind.Empty -> Icons.Outlined.Inbox
        is MessageStateKind.Error -> if (kind.error.isOffline) Icons.Outlined.WifiOff else Icons.Outlined.WarningAmber
        MessageStateKind.Informational -> Icons.Outlined.Info
    }
    val iconColor = when (kind) {
        is MessageStateKind.Error -> Palette.failedForeground
        MessageStateKind.Empty, MessageStateKind.Informational -> Palette.inkTertiary
    }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = Space.xxl, vertical = 44.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Space.m)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = iconColor,
            modifier = Modifier.size(30.dp)
        )
        Text(
            text = title,
            style = TypeFace.heading(15f),
            color = Palette.ink,
            textAlign = TextAlign.Center
        )
        if (message != null) {
            Text(
                text = message,
                style = TypeFace.body(13f),
                color = Palette.inkTertiary,
                textAlign = TextAlign.Center
            )
        }
        if (actionTitle != null && onAction != null) {
            Button(
                onClick = onAction,
                shape = RoundedCornerShape(Radius.pill),
                colors = ButtonDefaults.buttonColors(
                    containerColor = Palette.ink,
                    contentColor = Palette.canvas
                ),
                contentPadding = PaddingValues(horizontal = Space.l, vertical = Space.s),
                modifier = Modifier.padding(top = Space.xxs)
            ) {
                Text(
                    text = actionTitle,
                    style = TypeFace.heading(13.5f)
                )
            }
        }
    }
}

// MARK: - 加载指示

@Composable
fun LoadingLine(text: String, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(vertical = Space.l),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        CircularProgressIndicator(
            modifier = Modifier.size(16.dp),
            strokeWidth = 2.dp,
            color = Palette.inkTertiary
        )
        Spacer(modifier = Modifier.width(Space.s))
        Text(
            text = text,
            style = TypeFace.body(11.5f),
            color = Palette.inkTertiary
        )
    }
}

// MARK: - 错误提示条

enum class InlineNoticeKind {
    WARNING,
    ERROR
}

@Composable
fun InlineNotice(
    text: String,
    detail: String? = null,
    kind: InlineNoticeKind = InlineNoticeKind.WARNING,
    modifier: Modifier = Modifier
) {
    val foreground = Palette.failedForeground
    val background = Palette.failedBackground
    val icon = if (kind == InlineNoticeKind.WARNING) Icons.Outlined.WarningAmber else Icons.Outlined.Cancel

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(background)
            .padding(horizontal = Space.m, vertical = 11.dp),
        horizontalArrangement = Arrangement.spacedBy(Space.s),
        verticalAlignment = Alignment.Top
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = foreground,
            modifier = Modifier
                .padding(top = 1.dp)
                .size(14.dp)
        )
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = text,
                style = TypeFace.body(12f),
                color = foreground
            )
            if (detail != null) {
                Text(
                    text = detail,
                    style = TypeFace.body(11f),
                    color = foreground.copy(alpha = 0.75f)
                )
            }
        }
    }
}

// MARK: - 圆角矩形输入框

@Composable
fun FieldBox(
    minHeight: Dp = 0.dp,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .then(if (minHeight > 0.dp) Modifier.heightIn(min = minHeight) else Modifier)
            .clip(RoundedCornerShape(Radius.medium))
            .background(Palette.surface)
            .border(1.dp, Palette.line, RoundedCornerShape(Radius.medium))
            .padding(horizontal = 14.dp, vertical = 13.dp),
        contentAlignment = Alignment.TopStart
    ) {
        content()
    }
}

// MARK: - 选择行

@Composable
fun SelectorRow(
    text: String,
    isPlaceholder: Boolean = false,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.medium))
            .background(Palette.surface)
            .border(1.dp, Palette.line, RoundedCornerShape(Radius.medium))
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        Text(
            text = text,
            style = TypeFace.body(15f),
            color = if (isPlaceholder) Palette.inkTertiary else Palette.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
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

// MARK: - 频道颜色选择

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChannelColorRow(
    selection: Int,
    onSelectionChange: (Int) -> Unit,
    enabled: Boolean = true,
    onSheetDismissed: (() -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val locale = LocalAppLocale.current
    var showsPicker by remember { mutableStateOf(false) }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.medium))
            .background(Palette.surface)
            .border(1.dp, Palette.line, RoundedCornerShape(Radius.medium))
            .clickable(enabled = enabled) { showsPicker = true }
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        Box(
            modifier = Modifier
                .size(16.dp)
                .clip(CircleShape)
                .background(ChannelTint.color(selection))
        )
        Text(
            text = ChannelColorName.name(selection, locale),
            style = TypeFace.body(15f),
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

    if (showsPicker) {
        ColorPickerSheet(
            selection = selection,
            onSelect = onSelectionChange,
            onDismiss = {
                showsPicker = false
                onSheetDismissed?.invoke()
            }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ColorPickerSheet(
    selection: Int,
    onSelect: (Int) -> Unit,
    onDismiss: () -> Unit
) {
    val locale = LocalAppLocale.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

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
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Space.xl, vertical = Space.s),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Spacer(modifier = Modifier.width(48.dp))
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                    NavTitle(text = L10n.string("channelEdit.color", locale))
                }
                TextButton(onClick = onDismiss) {
                    Text(
                        text = L10n.string("common.done", locale),
                        style = TypeFace.heading(15f),
                        color = Palette.ink
                    )
                }
            }

            LazyVerticalGrid(
                columns = GridCells.Fixed(4),
                contentPadding = PaddingValues(horizontal = Space.xl, vertical = Space.l),
                horizontalArrangement = Arrangement.spacedBy(18.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                items(ChannelTint.count) { index ->
                    val isSelected = selection == index
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(Space.xs),
                        modifier = Modifier
                            .clip(RoundedCornerShape(Radius.small))
                            .clickable { onSelect(index) }
                            .padding(vertical = 4.dp)
                    ) {
                        Box(
                            modifier = Modifier.size(52.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            if (isSelected) {
                                Box(
                                    modifier = Modifier
                                        .size(52.dp)
                                        .border(2.dp, Palette.ink, CircleShape)
                                )
                            }
                            Box(
                                modifier = Modifier
                                    .size(44.dp)
                                    .clip(CircleShape)
                                    .background(ChannelTint.color(index))
                            )
                        }
                        Text(
                            text = ChannelColorName.name(index, locale),
                            style = TypeFace.footnote,
                            color = Palette.inkTertiary,
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

// MARK: - 导航标题

@Composable
fun NavTitle(
    text: String,
    showsDot: Boolean = false,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Space.s)
    ) {
        if (showsDot) {
            Text(
                text = "·",
                style = TypeFace.heading(15f),
                color = Palette.inkTertiary
            )
        }
        Text(
            text = text,
            style = TypeFace.heading(15f),
            color = Palette.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

// MARK: - 品牌标识

@Composable
fun BrandMark(
    @DrawableRes drawableRes: Int,
    size: Dp = 26.dp,
    modifier: Modifier = Modifier
) {
    Image(
        painter = painterResource(id = drawableRes),
        contentDescription = null,
        modifier = modifier.size(size)
    )
}

// MARK: - 开关

@Composable
fun ChannelToggle(
    isOn: Boolean,
    isPending: Boolean,
    onToggle: (Boolean) -> Unit,
    modifier: Modifier = Modifier
) {
    val locale = LocalAppLocale.current
    val trackColor by animateColorAsState(
        targetValue = if (isOn) Palette.ink else Palette.ink.copy(alpha = 0.16f),
        label = "toggleTrack"
    )
    val thumbOffset by animateDpAsState(
        targetValue = if (isOn) 18.5.dp else 2.5.dp,
        label = "toggleThumb"
    )
    val a11yLabel = L10n.string("channel.toggle.accessibility", locale)
    val a11yState = L10n.string(if (isOn) "common.on" else "common.off", locale)

    Box(
        modifier = modifier
            .width(38.dp)
            .height(22.dp)
            .alpha(if (isPending) 0.5f else 1f)
            .clip(CircleShape)
            .background(trackColor)
            .clickable(
                enabled = !isPending,
                role = Role.Switch,
                interactionSource = remember { MutableInteractionSource() },
                indication = null
            ) { onToggle(!isOn) }
            .semantics { contentDescription = "$a11yLabel: $a11yState" },
        contentAlignment = Alignment.CenterStart
    ) {
        Box(
            modifier = Modifier
                .offset(x = thumbOffset)
                .size(17.dp)
                .clip(CircleShape)
                .background(Color.White)
        )
    }
}
