package com.tangsong404.reachnews.domain

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters

// MARK: - 分页参数

object Pagination {
    const val DEFAULT_LIMIT = 20
    const val MAX_LIMIT = 100
    const val MIN_LIMIT = 1

    fun sanitizedLimit(requested: Int): Int {
        if (requested <= 0) return DEFAULT_LIMIT
        return minOf(requested, MAX_LIMIT)
    }

    fun sanitizedCursor(raw: String?): String? {
        val value = raw?.toIntOrNull() ?: return null
        if (value < 0) return null
        return value.toString()
    }

    fun queryItems(cursor: String?, limit: Int): List<Pair<String, String>> {
        val items = mutableListOf("limit" to sanitizedLimit(limit).toString())
        val validCursor = sanitizedCursor(cursor)
        if (validCursor != null && validCursor != "0") {
            items.add("cursor" to validCursor)
        }
        return items
    }
}

// MARK: - 轮询基线

object PollingBaseline {
    private val isoFormatter = DateTimeFormatter.ISO_INSTANT

    fun next(baseline: Instant?, payload: CursorPayload): Instant? {
        val newest = payload.latestBriefAt ?: return baseline
        if (baseline == null) return newest
        return if (newest.isAfter(baseline)) newest else baseline
    }

    fun sinceString(baseline: Instant?): String {
        val instant = baseline ?: Instant.EPOCH
        return isoFormatter.format(instant)
    }
}

// MARK: - 日报流筛选

enum class FeedTimeFilter(val labelKey: String) {
    ALL("filter.time.all"),
    THIS_WEEK("filter.time.week"),
    THIS_MONTH("filter.time.month"),
    LAST_THREE_MONTHS("filter.time.quarter"),
    CUSTOM("filter.time.custom");

    val isCustom: Boolean get() = this == CUSTOM
}

data class ClosedInstantRange(
    val lowerBound: Instant,
    val upperBound: Instant
) {
    fun contains(instant: Instant): Boolean =
        !instant.isBefore(lowerBound) && !instant.isAfter(upperBound)
}

data class FeedFilter(
    val time: FeedTimeFilter = FeedTimeFilter.ALL,
    val startDate: LocalDate? = null,
    val endDate: LocalDate? = null,
    val channelIDs: Set<String> = emptySet()
) {
    val isActive: Boolean
        get() = time != FeedTimeFilter.ALL || channelIDs.isNotEmpty()

    val activeDimensionCount: Int
        get() {
            var count = 0
            if (time != FeedTimeFilter.ALL) count += 1
            if (channelIDs.isNotEmpty()) count += 1
            return count
        }

    val dateRange: ClosedInstantRange?
        get() = resolvedRange(now = Instant.now())

    fun resolvedRange(now: Instant = Instant.now()): ClosedInstantRange? {
        val zone: ZoneId = DisplayTime.zoneId
        val zonedNow = now.atZone(zone)
        return when (time) {
            FeedTimeFilter.ALL -> null
            FeedTimeFilter.THIS_WEEK -> {
                val weekStart = zonedNow.toLocalDate()
                    .with(TemporalAdjusters.previousOrSame(DayOfWeek.SUNDAY))
                    .atStartOfDay(zone)
                    .toInstant()
                ClosedInstantRange(weekStart, now)
            }
            FeedTimeFilter.THIS_MONTH -> {
                val monthStart = zonedNow.toLocalDate()
                    .withDayOfMonth(1)
                    .atStartOfDay(zone)
                    .toInstant()
                ClosedInstantRange(monthStart, now)
            }
            FeedTimeFilter.LAST_THREE_MONTHS -> {
                val start = zonedNow.minusMonths(3).toInstant()
                ClosedInstantRange(start, now)
            }
            FeedTimeFilter.CUSTOM -> {
                val s = startDate ?: return null
                val e = endDate ?: return null
                val lowerDay = minOf(s, e)
                val upperDay = maxOf(s, e)
                val lower = lowerDay.atStartOfDay(zone).toInstant()
                val upper = upperDay.plusDays(1).atStartOfDay(zone).toInstant().minusMillis(1)
                ClosedInstantRange(lower, upper)
            }
        }
    }

    fun matches(brief: Brief): Boolean {
        if (channelIDs.isNotEmpty() && !channelIDs.contains(brief.channelID)) {
            return false
        }
        val range = dateRange ?: return true
        return range.contains(brief.createdAt)
    }

    val requiredLowerBound: Instant?
        get() = dateRange?.lowerBound
}

// MARK: - 日报流逻辑

data class BriefDayGroup(
    val day: LocalDate,
    val briefs: List<Brief>
)

object BriefFeed {
    fun merge(existing: List<Brief>, incoming: List<Brief>): List<Brief> {
        if (incoming.isEmpty()) return existing
        val seen = existing.map { it.id }.toMutableSet()
        val merged = existing.toMutableList()
        for (brief in incoming) {
            if (seen.add(brief.id)) {
                merged.add(brief)
            }
        }
        return merged.sortedByDescending { it.createdAt }
    }

    fun groupedByDay(briefs: List<Brief>): List<BriefDayGroup> {
        val buckets = linkedMapOf<LocalDate, MutableList<Brief>>()
        for (brief in briefs) {
            val day = DisplayTime.localDate(brief.createdAt)
            buckets.getOrPut(day) { mutableListOf() }.add(brief)
        }
        return buckets.keys
            .sortedDescending()
            .map { day -> BriefDayGroup(day = day, briefs = buckets[day].orEmpty()) }
    }

    fun search(briefs: List<Brief>, query: String): List<Brief> {
        val term = query.trim()
        if (term.isEmpty()) return briefs
        return briefs.filter { it.title.contains(term, ignoreCase = true) }
    }

    fun coversLowerBound(briefs: List<Brief>, bound: Instant?): Boolean {
        if (bound == null) return true
        val oldest = briefs.minOfOrNull { it.createdAt } ?: return true
        return !oldest.isAfter(bound)
    }

    fun filtered(briefs: List<Brief>, query: String, filter: FeedFilter): List<Brief> {
        return search(briefs, query).filter { filter.matches(it) }
    }
}
