package com.tangsong404.reachnews.domain

import java.net.URI
import java.time.Instant
import java.util.Calendar

// MARK: - 采集时间表

data class Schedule(
    private val rawTimesByWeekday: Map<String, List<String>> = emptyMap()
) {
    data class Weekday(
        val key: String,
        val calendarIndex: Int,
        val symbolKey: String,
        val shortKey: String
    ) {
        companion object {
            val all: List<Weekday> = listOf(
                Weekday("mon", Calendar.MONDAY, "weekday.mon", "weekday.mon.short"),
                Weekday("tue", Calendar.TUESDAY, "weekday.tue", "weekday.tue.short"),
                Weekday("wed", Calendar.WEDNESDAY, "weekday.wed", "weekday.wed.short"),
                Weekday("thu", Calendar.THURSDAY, "weekday.thu", "weekday.thu.short"),
                Weekday("fri", Calendar.FRIDAY, "weekday.fri", "weekday.fri.short"),
                Weekday("sat", Calendar.SATURDAY, "weekday.sat", "weekday.sat.short"),
                Weekday("sun", Calendar.SUNDAY, "weekday.sun", "weekday.sun.short")
            )

            fun keyForCalendarIndex(index: Int): String =
                all.firstOrNull { it.calendarIndex == index }?.key ?: "mon"
        }
    }

    val timesByWeekday: Map<String, List<String>> = weekdays.associate { weekday ->
        weekday.key to normalized(rawTimesByWeekday[weekday.key].orEmpty())
    }

    val isEmpty: Boolean
        get() = timesByWeekday.values.all { it.isEmpty() }

    fun times(forWeekday: Weekday): List<String> = timesByWeekday[forWeekday.key].orEmpty()

    fun isEnabled(weekday: Weekday): Boolean = times(forWeekday = weekday).isNotEmpty()

    val activeWeekdays: List<Weekday>
        get() = weekdays.filter(::isEnabled)

    val allTimes: List<String>
        get() = normalized(timesByWeekday.values.flatten())

    val configuredTimes: List<String>
        get() = allTimes

    fun toggled(weekday: Weekday, at: String = allTimes.firstOrNull() ?: "08:00"): Schedule {
        val next = timesByWeekday.toMutableMap()
        next[weekday.key] = if (isEnabled(weekday)) emptyList() else normalized(listOf(at))
        return Schedule(next)
    }

    fun withTimeSet(time: String, forWeekdays: List<Weekday>): Schedule {
        if (!isValid(time)) return this
        val next = timesByWeekday.toMutableMap()
        for (weekday in forWeekdays) {
            next[weekday.key] = listOf(time)
        }
        return Schedule(next)
    }

    fun weekdays(at: String): List<Weekday> =
        weekdays.filter { times(it) == listOf(at) }

    fun withAddedTime(time: String, to: Weekday): Schedule {
        val existing = times(to)
        if (existing.contains(time) || existing.size >= MAX_TIMES_PER_WEEKDAY) return this
        val next = timesByWeekday.toMutableMap()
        next[to.key] = normalized(existing + time)
        return Schedule(next)
    }

    fun canAddTime(to: Weekday): Boolean = times(to).size < MAX_TIMES_PER_WEEKDAY

    fun withRemovedTime(time: String, from: Weekday): Schedule {
        val next = timesByWeekday.toMutableMap()
        next[from.key] = times(from).filter { it != time }
        return Schedule(next)
    }

    fun toApiPayload(): Map<String, List<String>> {
        val payload = linkedMapOf<String, List<String>>()
        for (weekday in weekdays) {
            val times = times(weekday)
            if (times.isNotEmpty()) {
                payload[weekday.key] = times
            }
        }
        return payload
    }

    companion object {
        const val MAX_TIMES_PER_WEEKDAY = 5
        val weekdays: List<Weekday> = Weekday.all

        private fun normalized(times: List<String>): List<String> =
            times.filter(::isValid).distinct().sorted()

        fun isValid(value: String): Boolean {
            val parts = value.split(":")
            if (parts.size != 2) return false
            if (parts[0].length != 2 || parts[1].length != 2) return false
            val hour = parts[0].toIntOrNull() ?: return false
            val minute = parts[1].toIntOrNull() ?: return false
            return hour in 0..23 && minute in 0..59
        }
    }
}

// MARK: - 会话凭证

data class AuthSession(
    val token: String,
    val expiresAt: Instant,
    val userName: String
) {
    fun isExpired(now: Instant = Instant.now()): Boolean = !expiresAt.isAfter(now)
}

// MARK: - 频道

data class CollectorSkill(
    val id: String,
    val name: String,
    val description: String = "",
    val version: String = "",
    val available: Boolean = true,
    val reason: String? = null,
    val message: String? = null,
    val iconURLPath: String? = null
)

data class CollectionStatus(
    val available: Boolean,
    val pausedReason: String? = null
)

data class ChannelCreator(
    val id: String,
    val name: String,
    val avatarURLPath: String? = null
)

data class Channel(
    val id: String,
    val name: String,
    val prompt: String,
    val tone: String,
    val schedule: Schedule,
    val enabled: Boolean,
    val connectorIDs: List<String>,
    val connectors: List<ChannelConnector>,
    val lastBriefAt: Instant?,
    val kind: ChannelKind,
    val published: Boolean = false,
    val owner: ChannelOwner = ChannelOwner.CREATOR,
    val subscribed: Boolean = false,
    val subscriptionColor: String? = null,
    val subscriptionID: String? = null,
    val createdAt: Instant,
    val updatedAt: Instant,
    val collectorSkillIDs: List<String> = emptyList(),
    val collectorSkills: List<CollectorSkill> = emptyList(),
    val collectionStatus: CollectionStatus? = null,
    val creator: ChannelCreator? = null
) {
    val hasNoConnectors: Boolean get() = collectorSkillIDs.isEmpty() && connectorIDs.isEmpty()

    val warnsAboutMissingConnectors: Boolean
        get() = enabled && hasNoConnectors && owner.isCreator

    val canEdit: Boolean get() = owner.isCreator
    val canSubscribe: Boolean get() = published && !owner.isCreator && !subscribed
    val canUnsubscribe: Boolean get() = subscribed
    val isSubscription: Boolean get() = owner == ChannelOwner.SUBSCRIBER && subscribed

    val effectiveSubscriptionColor: String?
        get() = subscriptionColor?.trim()?.takeIf { it.isNotEmpty() }
}

// MARK: - 日报

data class BriefSection(
    val title: String,
    val entries: List<Entry>
) {
    val id: String get() = title
}

data class Entry(
    val title: String,
    val summary: String,
    val materialIDs: List<String>
) {
    val id: String get() = "$title|${materialIDs.joinToString(",")}"
}

data class Brief(
    val id: String,
    val channelID: String,
    val title: String,
    val summary: String? = null,
    val body: BriefBody? = null,
    val sections: List<BriefSection>,
    val memorySummary: String,
    val createdAt: Instant,
    val channelName: String? = null,
    val channelKind: ChannelKind? = null
) {
    val hasReadableBody: Boolean
        get() = body != null && !body.isEmpty

    val displaySummary: String?
        get() = summary?.trim()?.takeIf { it.isNotEmpty() }

    val entryCount: Int
        get() = sections.sumOf { it.entries.size }

    val materialCount: Int
        get() = sections.flatMap { it.entries }.flatMap { it.materialIDs }.toSet().size

    val allMaterialIDs: List<String>
        get() {
            val ordered = mutableListOf<String>()
            val seen = mutableSetOf<String>()
            for (section in sections) {
                for (entry in section.entries) {
                    for (id in entry.materialIDs) {
                        if (seen.add(id)) ordered.add(id)
                    }
                }
            }
            return ordered
        }
}

// MARK: - 素材

data class Material(
    val id: String,
    val title: String,
    val url: String,
    val publishedAt: Instant?,
    val sourceLabel: String?,
    val content: String
) {
    val host: String
        get() = runCatching { URI(url).host?.removePrefix("www.") }
            .getOrNull()
            ?.takeIf { it.isNotEmpty() }
            ?: url

    val monogram: String
        get() {
            val name = host.substringBefore(".")
            val letters = name.take(2).uppercase()
            return letters.ifEmpty { "··" }
        }
}

// MARK: - 连接器

data class ConnectorKey(
    val key: String,
    val configured: Boolean
) {
    val id: String get() = key
    val displayName: String get() = key
}

data class Connector(
    val id: String,
    val name: String,
    val kind: String = "skill",
    val description: String = "",
    val iconURLPath: String? = null,
    val version: String = "",
    val keys: List<ConnectorKey> = emptyList()
) {
    /// 没有 keys 的连接器恒为已连接；全部 keys 都 configured 才为已连接。
    val connected: Boolean get() = keys.isEmpty() || keys.all { it.configured }
    val hasKeys: Boolean get() = keys.isNotEmpty()
    val allKeysConfigured: Boolean get() = keys.isEmpty() || keys.all { it.configured }
    val requiresConnection: Boolean get() = hasKeys && !allKeysConfigured
    /// 只有一个待填写的凭据键时，直接进入输入页，不再经过键列表。
    val singleUnconfiguredKey: ConnectorKey?
        get() = keys.filter { !it.configured }.singleOrNull()
}

data class ConnectorCredentials(
    val id: String,
    val name: String,
    val keys: List<ConnectorKey>
) {
    val connected: Boolean get() = keys.isEmpty() || keys.all { it.configured }
    val requiresConnection: Boolean get() = keys.isNotEmpty() && !connected
}

data class ConnectorCredentialChange(
    val key: String,
    val configured: Boolean,
    val changed: Boolean
)

data class ChannelConnector(
    val id: String,
    val name: String?,
    val kind: String?,
    val removed: Boolean
) {
    val displayName: String get() = name ?: id
    val isUnavailable: Boolean get() = removed || name == null
}

// MARK: - 运行

data class Run(
    val id: String,
    val channelID: String?,
    val state: RunState,
    val trigger: RunTrigger,
    val startedAt: Instant?,
    val finishedAt: Instant?,
    val missedReason: MissedReason?,
    val createdAt: Instant
)

// MARK: - 追问

data class AskTurn(
    val id: String,
    val role: AskRole,
    val message: String,
    val createdAt: Instant
)

data class AskReply(
    val turn: AskTurn,
    val citedItemIDs: List<String>,
    val isDeterministic: Boolean
)

// MARK: - 轮询

data class CursorBrief(
    val id: String,
    val channelID: String,
    val title: String,
    val createdAt: Instant
)

data class CursorChannel(
    val id: String,
    val name: String,
    val enabled: Boolean,
    val updatedAt: Instant
)

data class CursorPayload(
    val briefs: List<CursorBrief>,
    val channels: List<CursorChannel>
) {
    val latestBriefAt: Instant?
        get() = briefs.maxOfOrNull { it.createdAt }
}

// MARK: - 分页

data class Page<T>(
    val items: List<T>,
    val nextCursor: String?
)

// MARK: - 频道编辑草稿

data class ChannelDraft(
    val name: String,
    val prompt: String,
    val tone: String,
    val schedule: Schedule,
    val enabled: Boolean,
    val connectorIDs: List<String>,
    val collectorSkillIDs: List<String> = emptyList()
) {
    constructor(channel: Channel) : this(
        name = channel.name,
        prompt = channel.prompt,
        tone = channel.tone,
        schedule = channel.schedule,
        enabled = channel.enabled,
        connectorIDs = channel.connectorIDs,
        collectorSkillIDs = channel.collectorSkillIDs
    )

    fun changes(against: Channel): ChannelChanges {
        return ChannelChanges(
            name = if (name != against.name) name else null,
            prompt = if (prompt != against.prompt) prompt else null,
            tone = if (tone != against.tone) tone else null,
            schedule = if (schedule != against.schedule) schedule else null,
            enabled = if (enabled != against.enabled) enabled else null,
            collectorSkillIDs = if (collectorSkillIDs.toSet() != against.collectorSkillIDs.toSet()) collectorSkillIDs else null
        )
    }
}

data class ChannelChanges(
    val name: String? = null,
    val prompt: String? = null,
    val tone: String? = null,
    val schedule: Schedule? = null,
    val enabled: Boolean? = null,
    val collectorSkillIDs: List<String>? = null
) {
    val isEmpty: Boolean
        get() = name == null && prompt == null && tone == null && schedule == null &&
            enabled == null && collectorSkillIDs == null

    val changedFieldNames: List<String>
        get() = buildList {
            if (name != null) add("name")
            if (prompt != null) add("prompt")
            if (tone != null) add("tone")
            if (schedule != null) add("schedule")
            if (enabled != null) add("enabled")
            if (collectorSkillIDs != null) add("collectorSkillIds")
        }
}
