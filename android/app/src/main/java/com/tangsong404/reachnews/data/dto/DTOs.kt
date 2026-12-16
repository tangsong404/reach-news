package com.tangsong404.reachnews.data.dto

import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.APIErrorCode
import com.tangsong404.reachnews.domain.AskRole
import com.tangsong404.reachnews.domain.AskTurn
import com.tangsong404.reachnews.domain.AuthSession
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.BriefBody
import com.tangsong404.reachnews.domain.BriefParagraph
import com.tangsong404.reachnews.domain.BriefSection
import com.tangsong404.reachnews.domain.BriefSegment
import com.tangsong404.reachnews.domain.CaptchaConfig
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.ChannelChanges
import com.tangsong404.reachnews.domain.ChannelConnector
import com.tangsong404.reachnews.domain.ChannelCreator
import com.tangsong404.reachnews.domain.ChannelKind
import com.tangsong404.reachnews.domain.ChannelOwner
import com.tangsong404.reachnews.domain.CollectionStatus
import com.tangsong404.reachnews.domain.CollectorSkill
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.ConnectorCredentialChange
import com.tangsong404.reachnews.domain.ConnectorCredentials
import com.tangsong404.reachnews.domain.ConnectorKey
import com.tangsong404.reachnews.domain.CursorBrief
import com.tangsong404.reachnews.domain.CursorChannel
import com.tangsong404.reachnews.domain.CursorPayload
import com.tangsong404.reachnews.domain.Entry
import com.tangsong404.reachnews.domain.Material
import com.tangsong404.reachnews.domain.MissedReason
import com.tangsong404.reachnews.domain.Run
import com.tangsong404.reachnews.domain.RunState
import com.tangsong404.reachnews.domain.RunTrigger
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.domain.UserCapabilities
import com.tangsong404.reachnews.domain.UserProfile
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.intOrNull
import java.net.URI
import java.time.Instant
import java.time.format.DateTimeFormatter

// MARK: - JSON 日期解析

object JSONDate {
    fun parse(raw: String?): Instant? {
        if (raw.isNullOrEmpty()) return null
        return runCatching { Instant.parse(raw) }.getOrNull()
    }

    fun format(instant: Instant): String = DateTimeFormatter.ISO_INSTANT.format(instant)
}

// MARK: - 宽松布尔

@Serializable(with = FlexibleBoolSerializer::class)
data class FlexibleBool(val value: Boolean)

object FlexibleBoolSerializer : KSerializer<FlexibleBool> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("FlexibleBool", PrimitiveKind.BOOLEAN)

    override fun deserialize(decoder: Decoder): FlexibleBool {
        val jsonDecoder = decoder as? JsonDecoder
            ?: return FlexibleBool(decoder.decodeBoolean())
        val element = jsonDecoder.decodeJsonElement()
        val primitive = element as? JsonPrimitive ?: return FlexibleBool(false)
        primitive.booleanOrNull?.let { return FlexibleBool(it) }
        primitive.intOrNull?.let { return FlexibleBool(it != 0) }
        if (primitive.isString) {
            val lower = primitive.content.lowercase()
            return FlexibleBool(lower in setOf("1", "true", "yes"))
        }
        return FlexibleBool(false)
    }

    override fun serialize(encoder: Encoder, value: FlexibleBool) {
        encoder.encodeBoolean(value.value)
    }
}

// MARK: - 错误信封

@Serializable
data class ErrorEnvelope(
    val error: Payload
) {
    @Serializable
    data class Payload(
        val code: String,
        val message: String
    )

    val normalized: APIError
        get() = when (APIErrorCode.parse(error.code)) {
            APIErrorCode.Unauthorized -> APIError.Unauthorized
            APIErrorCode.TooManyAttempts -> APIError.TooManyAttempts
            APIErrorCode.InvalidConnector -> APIError.InvalidConnector(error.message)
            APIErrorCode.NotFound -> APIError.NotFound
            APIErrorCode.InvalidInput -> APIError.InvalidInput(error.message)
            APIErrorCode.Busy -> APIError.Busy(error.message)
            APIErrorCode.BadRequest -> APIError.BadRequest(error.message)
            APIErrorCode.InternalError -> APIError.Server(error.message)
            APIErrorCode.PresetsRemoved -> APIError.Removed(error.message)
            APIErrorCode.NotPublished -> APIError.NotPublished(error.message)
            APIErrorCode.OwnChannel -> APIError.OwnChannel(error.message)
            APIErrorCode.SubscriberReadOnly -> APIError.SubscriberReadOnly(error.message)
            APIErrorCode.CollectorMigrationRequired -> APIError.CollectorMigrationRequired
            APIErrorCode.CollectorSkillRequired -> APIError.CollectorSkillRequired(error.message)
            APIErrorCode.InvalidCollectorSkill -> APIError.InvalidCollectorSkill(error.message)
            APIErrorCode.ChannelQuotaExceeded -> APIError.ChannelQuotaExceeded(error.message)
            APIErrorCode.InvalidCredential -> APIError.InvalidCredential(error.message)
            APIErrorCode.CredentialNotPermitted -> APIError.CredentialNotPermitted(error.message)
            APIErrorCode.InvalidCredentialKey -> APIError.InvalidCredentialKey(error.message)
            APIErrorCode.SkillDisabled -> APIError.SkillDisabled(error.message)
            APIErrorCode.SkillDeleted -> APIError.SkillDeleted(error.message)
            APIErrorCode.CollectorRoleRequired -> APIError.CollectorRoleRequired(error.message)
            APIErrorCode.ShellEntrypointRequired -> APIError.ShellEntrypointRequired(error.message)
            APIErrorCode.CollectorUnavailable -> APIError.CollectorUnavailable(error.message)
            APIErrorCode.SkillApprovalRequired -> APIError.SkillApprovalRequired(error.message)
            APIErrorCode.SkillNotFound -> APIError.SkillNotFound(error.message)
            APIErrorCode.MethodNotAllowed -> APIError.MethodNotAllowed(error.message)
            is APIErrorCode.Unknown -> APIError.Server(error.message)
        }
}

// MARK: - 分页信封

@Serializable
data class PageEnvelope<Item>(
    val items: List<Item>,
    val nextCursor: String? = null
)

// MARK: - 频道

@Serializable
data class ChannelConnectorDTO(
    val id: String,
    val name: String? = null,
    val kind: String? = null,
    val removed: Boolean? = null
) {
    fun toDomain(): ChannelConnector = ChannelConnector(
        id = id,
        name = name,
        kind = kind,
        removed = removed ?: false
    )
}

@Serializable
data class CollectorSkillDTO(
    val id: String,
    val name: String? = null,
    val description: String? = null,
    val version: String? = null,
    val available: FlexibleBool? = null,
    val reason: String? = null,
    val message: String? = null,
    val iconUrl: String? = null
) {
    fun toDomain(): CollectorSkill = CollectorSkill(
        id = id,
        name = name ?: id,
        description = description.orEmpty(),
        version = version.orEmpty(),
        available = available?.value ?: true,
        reason = reason,
        message = message,
        iconURLPath = iconUrl
    )
}

@Serializable
data class CollectionStatusDTO(
    val available: FlexibleBool? = null,
    val pausedReason: String? = null
) {
    fun toDomain(): CollectionStatus = CollectionStatus(
        available = available?.value ?: false,
        pausedReason = pausedReason
    )
}

@Serializable
data class ChannelCreatorDTO(
    val id: String,
    val name: String,
    val avatarUrl: String? = null
) {
    fun toDomain(): ChannelCreator = ChannelCreator(id = id, name = name, avatarURLPath = avatarUrl)
}

@Serializable
data class ChannelDTO(
    val id: String,
    val name: String,
    val prompt: String? = null,
    val tone: String? = null,
    val schedule: Map<String, List<String>>? = null,
    val enabled: FlexibleBool? = null,
    val connectorIds: List<String>? = null,
    val connectors: List<ChannelConnectorDTO>? = null,
    val collectorSkillIds: List<String>? = null,
    val collectorSkills: List<CollectorSkillDTO>? = null,
    val collectionStatus: CollectionStatusDTO? = null,
    val creator: ChannelCreatorDTO? = null,
    val lastBriefAt: String? = null,
    val kind: String? = null,
    val published: FlexibleBool? = null,
    val owner: String? = null,
    val subscribed: FlexibleBool? = null,
    val subscriptionColor: String? = null,
    val subscriptionId: String? = null,
    val createdAt: String? = null,
    val updatedAt: String? = null
) {
    fun toDomain(): Channel = Channel(
        id = id,
        name = name,
        prompt = prompt.orEmpty(),
        tone = tone.orEmpty(),
        schedule = Schedule(schedule.orEmpty()),
        enabled = enabled?.value ?: false,
        connectorIDs = connectorIds.orEmpty(),
        connectors = connectors.orEmpty().map { it.toDomain() },
        lastBriefAt = JSONDate.parse(lastBriefAt),
        kind = ChannelKind.fromApi(kind),
        published = published?.value ?: false,
        owner = ChannelOwner.fromApi(owner),
        subscribed = subscribed?.value ?: false,
        subscriptionColor = subscriptionColor,
        subscriptionID = subscriptionId,
        createdAt = JSONDate.parse(createdAt) ?: Instant.EPOCH,
        updatedAt = JSONDate.parse(updatedAt) ?: Instant.EPOCH,
        collectorSkillIDs = collectorSkillIds.orEmpty(),
        collectorSkills = collectorSkills.orEmpty().map { it.toDomain() },
        collectionStatus = collectionStatus?.toDomain(),
        creator = creator?.toDomain()
    )
}

@Serializable
data class SubscriptionDTO(
    val id: String,
    val channelId: String,
    val color: String? = null,
    val createdAt: String? = null,
    val subscribed: FlexibleBool? = null
)

// MARK: - 日报

@Serializable
data class BriefSectionDTO(
    val title: String,
    val items: List<EntryDTO>? = null
) {
    @Serializable
    data class EntryDTO(
        val title: String,
        val summary: String? = null,
        val itemIds: List<String>? = null
    )

    fun toDomain(): BriefSection = BriefSection(
        title = title,
        entries = items.orEmpty().map {
            Entry(title = it.title, summary = it.summary.orEmpty(), materialIDs = it.itemIds.orEmpty())
        }
    )
}

@Serializable
data class BriefSegmentDTO(
    val type: String? = null,
    val text: String? = null,
    val url: String? = null,
    val itemId: String? = null
) {
    fun toDomain(): BriefSegment? {
        val content = text.orEmpty()
        if (content.isEmpty()) return null
        if ((type ?: "text") != "link" || url.isNullOrEmpty()) {
            return BriefSegment.Text(content)
        }
        val parsed = runCatching { URI(url) }.getOrNull()
        if (parsed == null || parsed.scheme.isNullOrEmpty()) {
            return BriefSegment.Text(content)
        }
        return BriefSegment.Link(text = content, url = url, itemID = itemId)
    }
}

@Serializable
data class BriefParagraphDTO(
    val segments: List<BriefSegmentDTO>? = null
) {
    fun toDomain(): BriefParagraph? {
        val parsed = segments.orEmpty().mapNotNull { it.toDomain() }
        return if (parsed.isEmpty()) null else BriefParagraph(parsed)
    }
}

@Serializable
data class BriefBodyDTO(
    val paragraphs: List<BriefParagraphDTO>? = null
) {
    fun toDomain(): BriefBody? {
        val parsed = paragraphs.orEmpty().mapNotNull { it.toDomain() }
        if (parsed.isEmpty()) return null
        val body = BriefBody(parsed)
        return if (body.isEmpty) null else body
    }
}

@Serializable
data class BriefDTO(
    val id: String,
    val channelId: String,
    val title: String,
    val summary: String? = null,
    val body: BriefBodyDTO? = null,
    val sections: List<BriefSectionDTO>? = null,
    val memorySummary: String? = null,
    val createdAt: String,
    val channelName: String? = null,
    val channelKind: String? = null
) {
    fun toDomain(): Brief = Brief(
        id = id,
        channelID = channelId,
        title = title,
        summary = summary,
        body = body?.toDomain(),
        sections = sections.orEmpty().map { it.toDomain() },
        memorySummary = memorySummary.orEmpty(),
        createdAt = JSONDate.parse(createdAt) ?: Instant.EPOCH,
        channelName = channelName,
        channelKind = channelKind?.let { ChannelKind.fromApi(it) }
    )
}

// MARK: - 连接器

@Serializable
data class ConnectorKeyDTO(
    val key: String,
    val configured: Boolean = false
) {
    fun toDomain(): ConnectorKey = ConnectorKey(key = key, configured = configured)
}

@Serializable
data class ConnectorDTO(
    val id: String,
    val name: String,
    val kind: String? = null,
    val description: String? = null,
    val iconUrl: String? = null,
    val version: String? = null,
    val keys: List<ConnectorKeyDTO>? = null,
    val connected: Boolean? = null
) {
    fun toDomain(): Connector {
        val mappedKeys = keys.orEmpty().map { it.toDomain() }
        return Connector(
            id = id,
            name = name,
            kind = kind ?: "skill",
            description = description.orEmpty(),
            iconURLPath = iconUrl,
            version = version.orEmpty(),
            keys = mappedKeys
        )
    }
}

@Serializable
data class ConnectorCredentialsDTO(
    val id: String,
    val name: String,
    val keys: List<ConnectorKeyDTO>? = null
) {
    fun toDomain(): ConnectorCredentials = ConnectorCredentials(
        id = id,
        name = name,
        keys = keys.orEmpty().map { it.toDomain() }
    )
}

@Serializable
data class ConnectorCredentialDeleteDTO(
    val key: String,
    val configured: Boolean = false,
    val changed: Boolean? = null
) {
    fun toDomain(): ConnectorCredentialChange = ConnectorCredentialChange(
        key = key,
        configured = configured,
        changed = changed ?: false
    )
}

@Serializable
data class ConnectorCredentialBody(
    val key: String,
    val value: String
) {
    override fun toString(): String = "ConnectorCredentialBody(key=$key, value=***)"
}

// MARK: - 素材

@Serializable
data class MaterialDTO(
    val id: String,
    val title: String,
    val url: String,
    val publishedAt: String? = null,
    val metadata: MetadataDTO? = null,
    val content: String? = null
) {
    @Serializable
    data class MetadataDTO(
        val source: String? = null,
        val rawFormat: String? = null
    )

    fun toDomain(): Material? {
        val parsed = runCatching { URI(url) }.getOrNull() ?: return null
        if (parsed.scheme.isNullOrEmpty()) return null
        return Material(
            id = id,
            title = title,
            url = url,
            publishedAt = JSONDate.parse(publishedAt),
            sourceLabel = metadata?.source,
            content = content.orEmpty()
        )
    }
}

// MARK: - 运行

@Serializable
data class RunDTO(
    val id: String,
    val channelId: String? = null,
    val state: String? = null,
    val trigger: String? = null,
    val startedAt: String? = null,
    val finishedAt: String? = null,
    val missedReason: String? = null,
    val createdAt: String? = null
) {
    fun toDomain(): Run = Run(
        id = id,
        channelID = channelId,
        state = RunState.fromApi(state),
        trigger = RunTrigger.parse(trigger),
        startedAt = JSONDate.parse(startedAt),
        finishedAt = JSONDate.parse(finishedAt),
        missedReason = MissedReason.parse(missedReason),
        createdAt = JSONDate.parse(createdAt) ?: Instant.EPOCH
    )
}

// MARK: - 追问

@Serializable
data class AskTurnDTO(
    val id: String,
    val role: String? = null,
    val message: String,
    val createdAt: String? = null,
    @SerialName("created_at") val createdAtLegacy: String? = null
) {
    fun toDomain(): AskTurn = AskTurn(
        id = id,
        role = AskRole.parse(role),
        message = message,
        createdAt = JSONDate.parse(createdAt ?: createdAtLegacy) ?: Instant.EPOCH
    )
}

@Serializable
data class AskResponseDTO(
    val message: String? = null,
    val answer: String,
    val citedItemIds: List<String>? = null,
    val deterministic: Boolean? = null
)

// MARK: - 轮询

@Serializable
data class CursorBriefDTO(
    val id: String,
    val channelId: String? = null,
    @SerialName("channel_id") val channelIdLegacy: String? = null,
    val title: String,
    val createdAt: String? = null,
    @SerialName("created_at") val createdAtLegacy: String? = null
) {
    fun toDomain(): CursorBrief = CursorBrief(
        id = id,
        channelID = channelId ?: channelIdLegacy.orEmpty(),
        title = title,
        createdAt = JSONDate.parse(createdAt ?: createdAtLegacy) ?: Instant.EPOCH
    )
}

@Serializable
data class CursorChannelDTO(
    val id: String,
    val name: String,
    val enabled: FlexibleBool? = null,
    val updatedAt: String? = null,
    @SerialName("updated_at") val updatedAtLegacy: String? = null
) {
    fun toDomain(): CursorChannel = CursorChannel(
        id = id,
        name = name,
        enabled = enabled?.value ?: false,
        updatedAt = JSONDate.parse(updatedAt ?: updatedAtLegacy) ?: Instant.EPOCH
    )
}

@Serializable
data class CursorDTO(
    val briefs: List<CursorBriefDTO>? = null,
    val channels: List<CursorChannelDTO>? = null
) {
    fun toDomain(): CursorPayload = CursorPayload(
        briefs = briefs.orEmpty().map { it.toDomain() },
        channels = channels.orEmpty().map { it.toDomain() }
    )
}

// MARK: - 登录 / 注册 / 个人资料 / 设置 / 健康检查

@Serializable
data class LoginRequest(
    val username: String,
    val password: String
)

@Serializable
data class LoginUserDTO(
    val id: String,
    val name: String,
    val email: String? = null,
    val tier: String? = null,
    val avatarUrl: String? = null,
    val channelCount: Int? = null
) {
    fun toDomain(): UserProfile = UserProfile(
        id = id,
        name = name,
        email = email,
        tier = tier.orEmpty(),
        avatarURLPath = avatarUrl,
        channelCount = channelCount
    )
}

@Serializable
data class CapabilitiesDTO(
    val tier: String? = null,
    val ask: Boolean? = null,
    val briefImages: Boolean? = null,
    val channelLimit: Int? = null
) {
    fun toDomain(): UserCapabilities = UserCapabilities(
        tier = tier.orEmpty(),
        ask = ask ?: true,
        briefImages = briefImages ?: false,
        channelLimit = channelLimit
    )
}

@Serializable
data class LoginResponseDTO(
    val token: String,
    val expiresAt: String? = null,
    val user: LoginUserDTO? = null,
    val capabilities: CapabilitiesDTO? = null
) {
    fun toSession(): AuthSession {
        val expires = JSONDate.parse(expiresAt) ?: throw APIError.DecodingFailed
        return AuthSession(token = token, expiresAt = expires, userName = user?.name.orEmpty())
    }
}

@Serializable
data class RegisterRequest(
    val nickname: String,
    val email: String,
    val password: String,
    val passwordConfirm: String,
    val inviteCode: String? = null,
    val captchaToken: String? = null,
    val emailCode: String? = null
)

@Serializable
data class MeResponseDTO(
    val id: String,
    val name: String,
    val email: String? = null,
    val tier: String? = null,
    val avatarUrl: String? = null,
    val createdAt: String? = null,
    val channelCount: Int? = null,
    val capabilities: CapabilitiesDTO? = null
) {
    fun toProfile(): UserProfile = UserProfile(
        id = id,
        name = name,
        email = email,
        tier = tier.orEmpty(),
        avatarURLPath = avatarUrl,
        channelCount = channelCount
    )
}

@Serializable
data class ChangePasswordRequest(
    val currentPassword: String,
    val newPassword: String,
    val newPasswordConfirm: String,
    val emailCode: String
)

@Serializable
data class OKResponseDTO(val ok: Boolean? = null)

@Serializable
data class CaptchaConfigDTO(
    val enabled: Boolean? = null,
    val siteKey: String? = null
) {
    fun toDomain(): CaptchaConfig = CaptchaConfig(
        enabled = enabled ?: false,
        siteKey = siteKey
    )
}

@Serializable
data class EmailCodeRequest(
    val email: String,
    val purpose: String,
    val captchaToken: String? = null
)

@Serializable
data class EmailCodeFailureEnvelope(
    val error: ErrorEnvelope.Payload,
    val retryAfterSeconds: Int? = null
)

@Serializable
data class AvatarUploadResponseDTO(val avatarUrl: String? = null)

@Serializable
data class LogoutResponseDTO(
    val ok: Boolean? = null
)

@Serializable
data class DeleteChannelResponseDTO(
    val id: String,
    val deleted: Boolean? = null
)

@Serializable
data class SettingsDTO(
    val timeZone: String? = null
)

@Serializable
data class HealthDTO(
    val ok: Boolean,
    val service: String? = null,
    val time: String? = null
)

// MARK: - 请求体

@Serializable
data class AskRequestBody(
    val message: String
)

@Serializable
data class CreateChannelBody(
    val name: String,
    val prompt: String,
    val tone: String,
    val schedule: Map<String, List<String>>,
    val collectorSkillIds: List<String>,
    val enabled: Boolean
)

@Serializable
data class ChannelPatchBody(
    val name: String? = null,
    val prompt: String? = null,
    val tone: String? = null,
    val schedule: Map<String, List<String>>? = null,
    val enabled: Boolean? = null,
    val collectorSkillIds: List<String>? = null
) {
    constructor(changes: ChannelChanges) : this(
        name = changes.name,
        prompt = changes.prompt,
        tone = changes.tone,
        schedule = changes.schedule?.toApiPayload(),
        enabled = changes.enabled,
        collectorSkillIds = changes.collectorSkillIDs
    )
}

@Serializable
data class SubscribeBody(val color: String)

@Serializable
data class SubscriptionColorBody(val color: String)

@Serializable
data class ForkChannelBody(val name: String? = null)

@Serializable
data class UnsubscribeResponseDTO(
    val channelId: String,
    val subscribed: FlexibleBool? = null
)
