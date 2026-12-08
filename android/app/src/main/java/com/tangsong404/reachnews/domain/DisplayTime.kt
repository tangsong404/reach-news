package com.tangsong404.reachnews.domain

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

// MARK: - 时区来源

object ServiceTimeZone {
    const val FALLBACK_IDENTIFIER = "Asia/Shanghai"

    fun resolve(raw: String?): ZoneId {
        val trimmed = raw?.trim()
        if (trimmed.isNullOrEmpty()) return ZoneId.of(FALLBACK_IDENTIFIER)
        return runCatching { ZoneId.of(trimmed) }.getOrElse { ZoneId.of(FALLBACK_IDENTIFIER) }
    }

    fun displayIdentifier(raw: String?): String {
        val trimmed = raw?.trim()
        if (trimmed.isNullOrEmpty()) return FALLBACK_IDENTIFIER
        return runCatching {
            ZoneId.of(trimmed)
            trimmed
        }.getOrElse { FALLBACK_IDENTIFIER }
    }
}

// MARK: - 时间展示

object DisplayTime {
    @Volatile
    private var activeZoneId: ZoneId = ServiceTimeZone.resolve(null)

    val zoneId: ZoneId
        get() = activeZoneId

    val timeZoneIdentifier: String
        get() = activeZoneId.id

    fun setZoneId(zone: ZoneId) {
        activeZoneId = zone
    }

    fun clock(instant: Instant, locale: Locale = Locale.getDefault()): String =
        format(instant, "HH:mm", locale)

    fun monthDayTime(instant: Instant, locale: Locale = Locale.getDefault()): String {
        val pattern = if (isChinese(locale)) "M月d日 HH:mm" else "MMM d, HH:mm"
        return format(instant, pattern, locale)
    }

    fun monthDay(instant: Instant, locale: Locale = Locale.getDefault()): String {
        val pattern = if (isChinese(locale)) "M月d日" else "MMM d"
        return format(instant, pattern, locale)
    }

    fun longDate(instant: Instant, locale: Locale = Locale.getDefault()): String {
        val pattern = if (isChinese(locale)) "yyyy年M月d日" else "MMM d, yyyy"
        return format(instant, pattern, locale)
    }

    fun monthDayWeekday(instant: Instant, locale: Locale = Locale.getDefault()): String {
        val pattern = if (isChinese(locale)) "M月d日 EEEE" else "MMM d, EEEE"
        return format(instant, pattern, locale)
    }

    fun dayRuleTitle(
        day: LocalDate,
        now: Instant = Instant.now(),
        locale: Locale = Locale.getDefault()
    ): String {
        val today = now.atZone(activeZoneId).toLocalDate()
        return when (day) {
            today -> L10n.string("feed.day.today", locale)
            today.minusDays(1) -> L10n.string("feed.day.yesterday", locale)
            else -> {
                val pattern = if (isChinese(locale)) "M月d日" else "MMM d"
                day.format(DateTimeFormatter.ofPattern(pattern, locale))
            }
        }
    }

    fun dayRuleTitle(
        instant: Instant,
        now: Instant = Instant.now(),
        locale: Locale = Locale.getDefault()
    ): String = dayRuleTitle(instant.atZone(activeZoneId).toLocalDate(), now, locale)

    fun localDate(instant: Instant): LocalDate =
        instant.atZone(activeZoneId).toLocalDate()

    fun isSameDay(a: Instant, b: Instant): Boolean =
        localDate(a) == localDate(b)

    fun zoned(instant: Instant): ZonedDateTime =
        instant.atZone(activeZoneId)

    private fun format(instant: Instant, pattern: String, locale: Locale): String {
        val formatter = DateTimeFormatter.ofPattern(pattern, locale)
        return instant.atZone(activeZoneId).format(formatter)
    }

    private fun isChinese(locale: Locale): Boolean =
        locale.language.equals("zh", ignoreCase = true)
}

object BriefRelativeTime {
    fun string(
        instant: Instant,
        now: Instant = Instant.now(),
        locale: Locale = Locale.getDefault(),
        zoneId: ZoneId = DisplayTime.zoneId
    ): String {
        val elapsedSeconds = maxOf(0L, now.epochSecond - instant.epochSecond)
        if (elapsedSeconds < 60L) return L10n.string("feed.time.justNow", locale)
        if (elapsedSeconds < 3600L) return L10n.format("feed.time.minutesAgo", locale, (elapsedSeconds / 60L).toInt())
        if (elapsedSeconds < 86400L) return L10n.format("feed.time.hoursAgo", locale, (elapsedSeconds / 3600L).toInt())
        val zdt = instant.atZone(zoneId)
        val nowZdt = now.atZone(zoneId)
        val sameYear = zdt.year == nowZdt.year
        val isZh = locale.language.lowercase().startsWith("zh")
        val pattern = when {
            isZh && sameYear -> "M月d日"
            isZh -> "yyyy年M月d日"
            sameYear -> "MMM d"
            else -> "MMM d, yyyy"
        }
        return DateTimeFormatter.ofPattern(pattern, locale).format(zdt)
    }
}
