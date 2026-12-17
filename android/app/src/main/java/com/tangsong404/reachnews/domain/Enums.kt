package com.tangsong404.reachnews.domain

// MARK: - 频道类型

enum class ChannelKind(val apiValue: String) {
    CHANNEL("channel"),
    FOLLOW("follow");

    val isFollow: Boolean get() = this == FOLLOW

    companion object {
        fun fromApi(value: String?): ChannelKind =
            entries.firstOrNull { it.apiValue == value } ?: CHANNEL
    }
}

// MARK: - 当前用户相对频道的身份

enum class ChannelOwner(val apiValue: String) {
    CREATOR("creator"),
    SUBSCRIBER("subscriber");

    val isCreator: Boolean get() = this == CREATOR

    companion object {
        fun fromApi(value: String?): ChannelOwner =
            entries.firstOrNull { it.apiValue == value } ?: CREATOR
    }
}

// MARK: - 运行状态

enum class RunState(val apiValue: String) {
    QUEUED("queued"),
    COLLECTING("collecting"),
    WRITING("writing"),
    PUBLISHED("published"),
    FAILED("failed"),
    MISSED("missed"),
    CANCELLED("cancelled");

    val isRunning: Boolean
        get() = this == QUEUED || this == COLLECTING || this == WRITING

    val producedBrief: Boolean
        get() = this == PUBLISHED

    companion object {
        fun fromApi(value: String?): RunState =
            entries.firstOrNull { it.apiValue == value } ?: CANCELLED
    }
}

// MARK: - 错过原因

sealed class MissedReason {
    data object NoMaterial : MissedReason()
    data object QueueTimeout : MissedReason()
    data object ResumeWriting : MissedReason()
    data class Unknown(val value: String) : MissedReason()

    val rawValue: String
        get() = when (this) {
            NoMaterial -> "no-material"
            QueueTimeout -> "queue-timeout"
            ResumeWriting -> "resume-writing"
            is Unknown -> value
        }

    companion object {
        fun parse(raw: String?): MissedReason? {
            if (raw.isNullOrEmpty()) return null
            return when (raw) {
                "no-material" -> NoMaterial
                "queue-timeout" -> QueueTimeout
                "resume-writing" -> ResumeWriting
                else -> Unknown(raw)
            }
        }
    }
}

// MARK: - 错误码

sealed class APIErrorCode {
    data object Unauthorized : APIErrorCode()
    data object TooManyAttempts : APIErrorCode()
    data object InvalidConnector : APIErrorCode()
    data object NotFound : APIErrorCode()
    data object InvalidInput : APIErrorCode()
    data object Busy : APIErrorCode()
    data object BadRequest : APIErrorCode()
    data object InternalError : APIErrorCode()
    data object PresetsRemoved : APIErrorCode()
    data object NotPublished : APIErrorCode()
    data object OwnChannel : APIErrorCode()
    data object SubscriberReadOnly : APIErrorCode()
    data object CollectorMigrationRequired : APIErrorCode()
    data object CollectorSkillRequired : APIErrorCode()
    data object InvalidCollectorSkill : APIErrorCode()
    data object ChannelQuotaExceeded : APIErrorCode()
    data object InvalidCredential : APIErrorCode()
    data object CredentialNotPermitted : APIErrorCode()
    data object InvalidCredentialKey : APIErrorCode()
    data object SkillDisabled : APIErrorCode()
    data object SkillDeleted : APIErrorCode()
    data object CollectorRoleRequired : APIErrorCode()
    data object ShellEntrypointRequired : APIErrorCode()
    data object CollectorUnavailable : APIErrorCode()
    data object SkillApprovalRequired : APIErrorCode()
    data object SkillNotFound : APIErrorCode()
    data object MethodNotAllowed : APIErrorCode()
    data class Unknown(val value: String) : APIErrorCode()

    val rawValue: String
        get() = when (this) {
            Unauthorized -> "unauthorized"
            TooManyAttempts -> "too_many_attempts"
            InvalidConnector -> "invalid_connector"
            NotFound -> "not_found"
            InvalidInput -> "invalid_input"
            Busy -> "busy"
            BadRequest -> "bad_request"
            InternalError -> "internal_error"
            PresetsRemoved -> "presets_removed"
            NotPublished -> "not_published"
            OwnChannel -> "own_channel"
            SubscriberReadOnly -> "subscriber_read_only"
            CollectorMigrationRequired -> "collector_migration_required"
            CollectorSkillRequired -> "collector_skill_required"
            InvalidCollectorSkill -> "invalid_collector_skill"
            ChannelQuotaExceeded -> "channel_quota_exceeded"
            InvalidCredential -> "invalid_credential"
            CredentialNotPermitted -> "credential_not_permitted"
            InvalidCredentialKey -> "invalid_credential_key"
            SkillDisabled -> "skill_disabled"
            SkillDeleted -> "skill_deleted"
            CollectorRoleRequired -> "collector_role_required"
            ShellEntrypointRequired -> "shell_entrypoint_required"
            CollectorUnavailable -> "collector_unavailable"
            SkillApprovalRequired -> "skill_approval_required"
            SkillNotFound -> "skill_not_found"
            MethodNotAllowed -> "method_not_allowed"
            is Unknown -> value
        }

    companion object {
        fun parse(raw: String): APIErrorCode = when (raw) {
            "unauthorized" -> Unauthorized
            "too_many_attempts" -> TooManyAttempts
            "invalid_connector" -> InvalidConnector
            "not_found" -> NotFound
            "invalid_input" -> InvalidInput
            "busy" -> Busy
            "bad_request" -> BadRequest
            "internal_error" -> InternalError
            "presets_removed" -> PresetsRemoved
            "not_published" -> NotPublished
            "own_channel" -> OwnChannel
            "subscriber_read_only" -> SubscriberReadOnly
            "collector_migration_required" -> CollectorMigrationRequired
            "collector_skill_required" -> CollectorSkillRequired
            "invalid_collector_skill" -> InvalidCollectorSkill
            "channel_quota_exceeded" -> ChannelQuotaExceeded
            "invalid_credential" -> InvalidCredential
            "credential_not_permitted" -> CredentialNotPermitted
            "invalid_credential_key" -> InvalidCredentialKey
            "skill_disabled" -> SkillDisabled
            "skill_deleted" -> SkillDeleted
            "collector_role_required" -> CollectorRoleRequired
            "shell_entrypoint_required" -> ShellEntrypointRequired
            "collector_unavailable" -> CollectorUnavailable
            "skill_approval_required" -> SkillApprovalRequired
            "skill_not_found" -> SkillNotFound
            "method_not_allowed" -> MethodNotAllowed
            else -> Unknown(raw)
        }
    }
}

// MARK: - 运行触发方式

enum class RunTrigger(val apiValue: String) {
    MANUAL("manual"),
    SCHEDULE("schedule"),
    REGENERATE("regenerate"),
    RETRY("retry"),
    RESUME("resume"),
    FAILURE_RETRY("failure-retry"),
    UNKNOWN("unknown");

    companion object {
        fun parse(raw: String?): RunTrigger =
            entries.firstOrNull { it.apiValue == raw } ?: UNKNOWN
    }
}

// MARK: - 追问角色

enum class AskRole(val apiValue: String) {
    USER("user"),
    ASSISTANT("assistant");

    companion object {
        fun parse(raw: String?): AskRole =
            entries.firstOrNull { it.apiValue == raw } ?: ASSISTANT
    }
}

// MARK: - 归一化后的 API 错误

sealed class APIError(override val message: String? = null) : Exception(message) {
    data object Offline : APIError()
    data class Transport(val detail: String) : APIError(detail)
    data object Unauthorized : APIError()
    data object NotFound : APIError()
    data class InvalidInput(val detail: String) : APIError(detail)
    data object TooManyAttempts : APIError()
    data class InvalidConnector(val detail: String) : APIError(detail)
    data class Busy(val detail: String) : APIError(detail)
    data class BadRequest(val detail: String) : APIError(detail)
    data class Server(val detail: String) : APIError(detail)
    data object DecodingFailed : APIError()
    data object InvalidConfiguration : APIError()
    data class Removed(val detail: String) : APIError(detail)
    data class NotPublished(val detail: String) : APIError(detail)
    data class OwnChannel(val detail: String) : APIError(detail)
    data class SubscriberReadOnly(val detail: String) : APIError(detail)
    data object CollectorMigrationRequired : APIError()
    data class CollectorSkillRequired(val detail: String) : APIError(detail)
    data class InvalidCollectorSkill(val detail: String) : APIError(detail)
    data class ChannelQuotaExceeded(val detail: String) : APIError(detail)
    data class InvalidCredential(val detail: String) : APIError(detail)
    data class CredentialNotPermitted(val detail: String) : APIError(detail)
    data class InvalidCredentialKey(val detail: String) : APIError(detail)
    data class SkillDisabled(val detail: String) : APIError(detail)
    data class SkillDeleted(val detail: String) : APIError(detail)
    data class CollectorRoleRequired(val detail: String) : APIError(detail)
    data class ShellEntrypointRequired(val detail: String) : APIError(detail)
    data class CollectorUnavailable(val detail: String) : APIError(detail)
    data class SkillApprovalRequired(val detail: String) : APIError(detail)
    data class SkillNotFound(val detail: String) : APIError(detail)
    data class MethodNotAllowed(val detail: String) : APIError(detail)

    val errorCode: APIErrorCode?
        get() = when (this) {
            Unauthorized -> APIErrorCode.Unauthorized
            TooManyAttempts -> APIErrorCode.TooManyAttempts
            is InvalidConnector -> APIErrorCode.InvalidConnector
            NotFound -> APIErrorCode.NotFound
            is InvalidInput -> APIErrorCode.InvalidInput
            is Busy -> APIErrorCode.Busy
            is BadRequest -> APIErrorCode.BadRequest
            is Server -> APIErrorCode.InternalError
            is Removed -> APIErrorCode.PresetsRemoved
            is NotPublished -> APIErrorCode.NotPublished
            is OwnChannel -> APIErrorCode.OwnChannel
            is SubscriberReadOnly -> APIErrorCode.SubscriberReadOnly
            CollectorMigrationRequired -> APIErrorCode.CollectorMigrationRequired
            is CollectorSkillRequired -> APIErrorCode.CollectorSkillRequired
            is InvalidCollectorSkill -> APIErrorCode.InvalidCollectorSkill
            is ChannelQuotaExceeded -> APIErrorCode.ChannelQuotaExceeded
            is InvalidCredential -> APIErrorCode.InvalidCredential
            is CredentialNotPermitted -> APIErrorCode.CredentialNotPermitted
            is InvalidCredentialKey -> APIErrorCode.InvalidCredentialKey
            is SkillDisabled -> APIErrorCode.SkillDisabled
            is SkillDeleted -> APIErrorCode.SkillDeleted
            is CollectorRoleRequired -> APIErrorCode.CollectorRoleRequired
            is ShellEntrypointRequired -> APIErrorCode.ShellEntrypointRequired
            is CollectorUnavailable -> APIErrorCode.CollectorUnavailable
            is SkillApprovalRequired -> APIErrorCode.SkillApprovalRequired
            is SkillNotFound -> APIErrorCode.SkillNotFound
            is MethodNotAllowed -> APIErrorCode.MethodNotAllowed
            Offline, is Transport, DecodingFailed, InvalidConfiguration -> null
        }

    val isOffline: Boolean get() = this is Offline
    val isBusy: Boolean get() = this is Busy
    val isTooManyAttempts: Boolean get() = this is TooManyAttempts

    val messageKey: String
        get() = when (this) {
            Offline -> "error.offline"
            is Transport -> "error.transport"
            Unauthorized -> "error.unauthorized"
            TooManyAttempts -> "error.tooManyAttempts"
            is InvalidConnector -> "error.invalidConnector"
            NotFound -> "error.notFound"
            is InvalidInput -> "error.invalidInput"
            is Busy -> "error.busy"
            is BadRequest -> "error.badRequest"
            is Server -> "error.server"
            DecodingFailed -> "error.decoding"
            InvalidConfiguration -> "error.configuration"
            is Removed -> "error.presetsRemoved"
            is NotPublished -> "error.notPublished"
            is OwnChannel -> "error.ownChannel"
            is SubscriberReadOnly -> "error.subscriberReadOnly"
            CollectorMigrationRequired -> "error.collectorMigrationRequired"
            is CollectorSkillRequired -> "error.collectorSkillRequired"
            is InvalidCollectorSkill -> "error.invalidCollectorSkill"
            is ChannelQuotaExceeded -> "error.channelQuotaExceeded"
            is InvalidCredential -> "error.invalidCredential"
            is CredentialNotPermitted -> "error.credentialNotPermitted"
            is InvalidCredentialKey -> "error.invalidCredentialKey"
            is SkillDisabled -> "error.skillDisabled"
            is SkillDeleted -> "error.skillDeleted"
            is CollectorRoleRequired -> "error.collectorRoleRequired"
            is ShellEntrypointRequired -> "error.shellEntrypointRequired"
            is CollectorUnavailable -> "error.collectorUnavailable"
            is SkillApprovalRequired -> "error.skillApprovalRequired"
            is SkillNotFound -> "error.skillNotFound"
            is MethodNotAllowed -> "error.methodNotAllowed"
        }

    val detailText: String?
        get() = when (this) {
            is InvalidConnector -> detail.takeIf { it.isNotEmpty() }
            is InvalidInput -> detail.takeIf { it.isNotEmpty() }
            is Busy -> detail.takeIf { it.isNotEmpty() }
            is BadRequest -> detail.takeIf { it.isNotEmpty() }
            is Server -> detail.takeIf { it.isNotEmpty() }
            is Removed -> detail.takeIf { it.isNotEmpty() }
            is NotPublished -> detail.takeIf { it.isNotEmpty() }
            is OwnChannel -> detail.takeIf { it.isNotEmpty() }
            is SubscriberReadOnly -> detail.takeIf { it.isNotEmpty() }
            is CollectorSkillRequired -> detail.takeIf { it.isNotEmpty() }
            is InvalidCollectorSkill -> detail.takeIf { it.isNotEmpty() }
            is ChannelQuotaExceeded -> detail.takeIf { it.isNotEmpty() }
            is InvalidCredential -> detail.takeIf { it.isNotEmpty() }
            is CredentialNotPermitted -> detail.takeIf { it.isNotEmpty() }
            is InvalidCredentialKey -> detail.takeIf { it.isNotEmpty() }
            is SkillDisabled -> detail.takeIf { it.isNotEmpty() }
            is SkillDeleted -> detail.takeIf { it.isNotEmpty() }
            is CollectorRoleRequired -> detail.takeIf { it.isNotEmpty() }
            is ShellEntrypointRequired -> detail.takeIf { it.isNotEmpty() }
            is CollectorUnavailable -> detail.takeIf { it.isNotEmpty() }
            is SkillApprovalRequired -> detail.takeIf { it.isNotEmpty() }
            is SkillNotFound -> detail.takeIf { it.isNotEmpty() }
            is MethodNotAllowed -> detail.takeIf { it.isNotEmpty() }
            is Transport -> detail.takeIf { it.isNotEmpty() }
            Offline, Unauthorized, TooManyAttempts, NotFound, DecodingFailed, InvalidConfiguration,
            CollectorMigrationRequired -> null
        }
}
