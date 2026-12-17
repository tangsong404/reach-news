package com.tangsong404.reachnews.design

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tangsong404.reachnews.domain.L10n
import java.util.Locale

enum class AppearanceMode(val rawValue: String, val labelKey: String) {
    SYSTEM("system", "appearance.mode.system"),
    LIGHT("light", "appearance.mode.light"),
    DARK("dark", "appearance.mode.dark");

    companion object {
        fun fromRaw(raw: String?): AppearanceMode =
            entries.firstOrNull { it.rawValue == raw } ?: SYSTEM
    }
}

enum class ReaderStyle(val rawValue: String, val labelKey: String) {
    EDITORIAL("editorial", "appearance.style.editorial"),
    PLAIN("plain", "appearance.style.plain");

    companion object {
        fun fromRaw(raw: String?): ReaderStyle =
            entries.firstOrNull { it.rawValue == raw } ?: EDITORIAL
    }
}

enum class ThemeTint(
    val rawValue: String,
    val labelKey: String,
    val lightColor: Color,
    val darkColor: Color
) {
    INK("ink", "appearance.tint.ink", Color(0xFF14140F), Color(0xFFF3F0E8)),
    AZURE("azure", "appearance.tint.azure", Color(0xFF2F6F9E), Color(0xFF7FB6DC)),
    EMERALD("emerald", "appearance.tint.emerald", Color(0xFF2E7D5B), Color(0xFF7FC9A6)),
    EMBER("ember", "appearance.tint.ember", Color(0xFFB05A2A), Color(0xFFD99366)),
    VIOLET("violet", "appearance.tint.violet", Color(0xFF6A4FA0), Color(0xFFAB95DB)),
    TEAL("teal", "appearance.tint.teal", Color(0xFF1F7A76), Color(0xFF6FC2BD));

    fun color(isDark: Boolean): Color = if (isDark) darkColor else lightColor

    companion object {
        fun fromRaw(raw: String?): ThemeTint =
            entries.firstOrNull { it.rawValue == raw } ?: INK
    }
}

// MARK: - 语义 token
//
// 两套视觉语言并存（ADR 0001）：日报、频道、我的走「编辑风」；追问走「近单色工具风」。

object Palette {
    // 编辑风：日报与频道（匹配参考视频暖纸底与纯白卡片层级）
    var canvas by mutableStateOf(Color(0xFFF3F0E8))
        private set
    var paper by mutableStateOf(Color(0xFFE9E5DC))
        private set
    var surface by mutableStateOf(Color(0xFFFFFFFF))
        private set
    var ink by mutableStateOf(Color(0xFF14140F))
        private set
    var inkSecondary by mutableStateOf(Color(0xFF53514A))
        private set
    var inkTertiary by mutableStateOf(Color(0xFF8B877E))
        private set
    var line by mutableStateOf(Color(0xFF14140F).copy(alpha = 0.08f))
        private set
    var lineStrong by mutableStateOf(Color(0xFF14140F).copy(alpha = 0.16f))
        private set
    var chip by mutableStateOf(Color(0xFFEAE6DD))
        private set
    var field by mutableStateOf(Color(0xFFFFFFFF))
        private set
    var accent by mutableStateOf(Color(0xFF14140F))
        private set

    // 追问风：近单色
    var askBackground by mutableStateOf(Color(0xFFF3F0E8))
        private set
    var askSurface by mutableStateOf(Color(0xFFFFFFFF))
        private set
    var askBubble by mutableStateOf(Color(0xFFEAE6DD))
        private set
    var askUser by mutableStateOf(Color(0xFF121211))
        private set
    var askUserText by mutableStateOf(Color(0xFFF7F6F4))
        private set

    // 状态：运行中 / 错过 / 失败
    var runningBackground by mutableStateOf(Color(0xFFEAF0EC))
        private set
    var runningForeground by mutableStateOf(Color(0xFF3D6B5C))
        private set
    var missedBackground by mutableStateOf(Color(0xFFEFEDE7))
        private set
    var missedForeground by mutableStateOf(Color(0xFF53514A))
        private set
    var failedBackground by mutableStateOf(Color(0xFFFAF0EC))
        private set
    var failedForeground by mutableStateOf(Color(0xFFA5452A))
        private set

    fun applyTheme(isDark: Boolean, style: ReaderStyle, tint: ThemeTint) {
        if (isDark) {
            canvas = if (style == ReaderStyle.EDITORIAL) Color(0xFF17140F) else Color(0xFF0C0C0C)
            paper = if (style == ReaderStyle.EDITORIAL) Color(0xFF1E1A14) else Color(0xFF171717)
            surface = if (style == ReaderStyle.EDITORIAL) Color(0xFF201E19) else Color(0xFF191919)
            ink = Color(0xFFF3F0E8)
            inkSecondary = Color(0xFFB5B0A6)
            inkTertiary = Color(0xFF827E75)
            line = Color(0xFFF3F0E8).copy(alpha = 0.10f)
            lineStrong = Color(0xFFF3F0E8).copy(alpha = 0.20f)
            chip = Color(0xFF2A2721)
            field = surface
            askBackground = canvas
            askSurface = surface
            askBubble = Color(0xFF2A2721)
            askUser = Color(0xFFF3F0E8)
            askUserText = Color(0xFF14140F)
            runningBackground = Color(0xFF1D2B25)
            runningForeground = Color(0xFF7FC9A6)
            missedBackground = Color(0xFF24221E)
            missedForeground = Color(0xFFB5B0A6)
            failedBackground = Color(0xFF2E1E19)
            failedForeground = Color(0xFFE08066)
        } else {
            canvas = if (style == ReaderStyle.EDITORIAL) Color(0xFFF3F0E8) else Color(0xFFFFFFFF)
            paper = if (style == ReaderStyle.EDITORIAL) Color(0xFFE9E5DC) else Color(0xFFF2F3F5)
            surface = if (style == ReaderStyle.EDITORIAL) Color(0xFFFFFFFF) else Color(0xFFF7F7F8)
            ink = Color(0xFF14140F)
            inkSecondary = Color(0xFF53514A)
            inkTertiary = Color(0xFF8B877E)
            line = Color(0xFF14140F).copy(alpha = 0.08f)
            lineStrong = Color(0xFF14140F).copy(alpha = 0.16f)
            chip = if (style == ReaderStyle.EDITORIAL) Color(0xFFEAE6DD) else Color(0xFFECEEEF)
            field = if (style == ReaderStyle.EDITORIAL) Color(0xFFFFFFFF) else Color(0xFFF7F7F8)
            askBackground = canvas
            askSurface = surface
            askBubble = chip
            askUser = Color(0xFF121211)
            askUserText = Color(0xFFF7F6F4)
            runningBackground = Color(0xFFEAF0EC)
            runningForeground = Color(0xFF3D6B5C)
            missedBackground = Color(0xFFEFEDE7)
            missedForeground = Color(0xFF53514A)
            failedBackground = Color(0xFFFAF0EC)
            failedForeground = Color(0xFFA5452A)
        }
        accent = tint.color(isDark)
    }

    // 频道标识色板
    val channelTints: List<Color> = listOf(
        Color(0xFF2F6F9E), // azure
        Color(0xFF2E7D5B), // emerald
        Color(0xFFB05A2A), // ember
        Color(0xFF8C3B63), // magenta
        Color(0xFF6A4FA0), // violet
        Color(0xFFB08615), // amber
        Color(0xFF1F7A76), // teal
        Color(0xFF9C2F2F), // brick
        Color(0xFF4A5D23), // olive
        Color(0xFF2E4E8F), // indigo
        Color(0xFF7A5C3E), // walnut
        Color(0xFF4A4A55)  // graphite
    )
}

// MARK: - 频道标识色

object ChannelTint {
    val paletteHexValues: List<String> = listOf(
        "#2F6F9E", "#2E7D5B", "#B05A2A", "#8C3B63", "#6A4FA0", "#B08615",
        "#1F7A76", "#9C2F2F", "#4A5D23", "#2E4E8F", "#7A5C3E", "#4A4A55"
    )

    val count: Int get() = Palette.channelTints.size

    fun paletteColorValue(at: Int): String =
        paletteHexValues[at.coerceIn(0, paletteHexValues.lastIndex)]

    fun paletteIndex(forColor: String?): Int? {
        val trimmed = forColor?.trim()
        if (trimmed.isNullOrEmpty()) return null
        val index = paletteHexValues.indexOfFirst { it.equals(trimmed, ignoreCase = true) }
        return if (index >= 0) index else null
    }

    fun fallbackIndex(forChannelID: String): Int {
        var accumulator = 0u
        for (scalar in forChannelID.codePoints()) {
            accumulator = accumulator * 31u + scalar.toUInt()
        }
        return (accumulator % count.toUInt()).toInt()
    }

    fun fallbackColor(forChannelID: String): Color =
        Palette.channelTints[fallbackIndex(forChannelID)]

    fun color(at: Int): Color =
        Palette.channelTints[at.coerceIn(0, Palette.channelTints.lastIndex)]

    fun leastUsedIndex(among: List<Int>): Int {
        val counts = IntArray(count)
        for (index in among) {
            if (index in 0 until count) counts[index] += 1
        }
        var bestIdx = 0
        var bestCount = counts[0]
        for (i in 1 until count) {
            if (counts[i] < bestCount) {
                bestCount = counts[i]
                bestIdx = i
            }
        }
        return bestIdx
    }
}

object ChannelColorName {
    private val keys = listOf(
        "color.azure", "color.emerald", "color.ember", "color.magenta",
        "color.violet", "color.amber", "color.teal", "color.brick",
        "color.olive", "color.indigo", "color.walnut", "color.graphite"
    )

    fun name(forIndex: Int, locale: Locale): String {
        val key = keys.getOrElse(forIndex) { keys[0] }
        return L10n.string(key, locale)
    }
}

// MARK: - 圆角与间距

object Radius {
    val small: Dp = 8.dp
    val medium: Dp = 12.dp
    val large: Dp = 16.dp
    val pill: Dp = 999.dp
}

object Space {
    val hairline: Dp = 1.dp
    val xxs: Dp = 4.dp
    val xs: Dp = 6.dp
    val s: Dp = 8.dp
    val m: Dp = 12.dp
    val l: Dp = 16.dp
    val xl: Dp = 22.dp
    val xxl: Dp = 28.dp
}

// MARK: - 字体

object TypeFace {
    var globalScale by mutableStateOf(1.0f)

    fun display(size: Float): TextStyle = TextStyle(
        fontSize = (size * globalScale).sp,
        fontWeight = FontWeight.Bold,
        fontFamily = FontFamily.SansSerif
    )

    fun title(size: Float): TextStyle = TextStyle(
        fontSize = (size * globalScale).sp,
        fontWeight = FontWeight.Bold,
        fontFamily = FontFamily.SansSerif
    )

    fun heading(size: Float): TextStyle = TextStyle(
        fontSize = (size * globalScale).sp,
        fontWeight = FontWeight.SemiBold,
        fontFamily = FontFamily.SansSerif
    )

    fun body(size: Float): TextStyle = TextStyle(
        fontSize = (size * globalScale).sp,
        fontWeight = FontWeight.Normal,
        fontFamily = FontFamily.SansSerif
    )

    fun label(size: Float): TextStyle = TextStyle(
        fontSize = (size * globalScale).sp,
        fontWeight = FontWeight.Medium,
        fontFamily = FontFamily.SansSerif
    )

    val footnote: TextStyle
        get() = TextStyle(
            fontSize = (12f * globalScale).sp,
            fontWeight = FontWeight.Normal,
            fontFamily = FontFamily.SansSerif
        )

    fun condensed(size: Float, weight: FontWeight = FontWeight.SemiBold): TextStyle = TextStyle(
        fontSize = size.sp,
        fontWeight = weight,
        fontFamily = FontFamily.SansSerif,
        fontFeatureSettings = "tnum"
    )

    fun monospacedDigits(size: Float, weight: FontWeight = FontWeight.SemiBold): TextStyle = TextStyle(
        fontSize = size.sp,
        fontWeight = weight,
        fontFamily = FontFamily.SansSerif,
        fontFeatureSettings = "tnum"
    )
}
