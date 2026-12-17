package com.tangsong404.reachnews.domain

// MARK: - 当前用户 & 能力 & 注册错误

data class UserProfile(
    val id: String,
    val name: String,
    val email: String?,
    val tier: String,
    val avatarURLPath: String?,
    val channelCount: Int?
)

data class UserCapabilities(
    val tier: String,
    val ask: Boolean,
    val briefImages: Boolean,
    val channelLimit: Int?
) {
    fun reachedChannelLimit(currentCount: Int): Boolean =
        channelLimit != null && currentCount >= channelLimit

    companion object {
        val UNKNOWN = UserCapabilities(tier = "", ask = true, briefImages = false, channelLimit = null)
    }
}

data class RegistrationError(
    val code: String,
    override val message: String
) : Exception(message) {
    val fallbackKey: String get() = "register.error.$code"
}

data class EmailCodeFailure(
    val code: String,
    val message: String,
    val retryAfterSeconds: Int?,
    val statusCode: Int
) {
    val isMailNotConfigured: Boolean get() = code == "mail_not_configured"
    val isCaptchaRequired: Boolean get() = code == "captcha_required" || code == "captcha_failed"

    companion object {
        val EMPTY_EMAIL = EmailCodeFailure(code = "email_required", message = "", retryAfterSeconds = null, statusCode = 0)
    }
}

sealed class EmailCodeOutcome {
    data object Sent : EmailCodeOutcome()
    data class Rejected(val failure: EmailCodeFailure) : EmailCodeOutcome()
}

data class CaptchaConfig(
    val enabled: Boolean,
    val siteKey: String?
)
