package com.tangsong404.reachnews.state

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.data.BaseURLDefaults
import com.tangsong404.reachnews.data.CredentialProviding
import com.tangsong404.reachnews.data.PreferencesStoring
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.AuthSession
import com.tangsong404.reachnews.domain.CaptchaConfig
import com.tangsong404.reachnews.domain.EmailCodeFailure
import com.tangsong404.reachnews.domain.EmailCodeOutcome
import com.tangsong404.reachnews.domain.RegistrationError
import com.tangsong404.reachnews.domain.UserCapabilities
import com.tangsong404.reachnews.domain.UserProfile
import java.time.Instant
import kotlin.math.ceil

@Stable
class SessionStore(
    private val credentials: CredentialProviding,
    private val preferences: PreferencesStoring,
    private val makeClient: (String) -> APIClient,
    private val onScopeChanged: () -> Unit = {}
) {
    sealed class State {
        data object SignedOut : State()
        data object SigningIn : State()
        data object SignedIn : State()
        data class Failed(val error: APIError) : State()
    }

    var state by mutableStateOf<State>(State.SignedOut)
        private set
    var session by mutableStateOf<AuthSession?>(null)
        private set
    var profile by mutableStateOf<UserProfile?>(null)
        private set
    var capabilities by mutableStateOf(UserCapabilities.UNKNOWN)
        private set
    var isRegistering by mutableStateOf(false)
        private set
    private var _baseURLString by mutableStateOf(preferences.baseURLString)
    var baseURLString: String
        get() = _baseURLString
        set(value) {
            if (_baseURLString != value) {
                _baseURLString = value
                onScopeChanged()
            }
        }
    var username by mutableStateOf("")
    var password by mutableStateOf("")

    private var blockedUntil: Instant? = null

    init {
        val token = credentials.token()
        val expires = credentials.expiresAt()
        if (!token.isNullOrEmpty() && expires != null && expires.isAfter(Instant.now())) {
            session = AuthSession(token = token, expiresAt = expires, userName = "")
            state = State.SignedIn
        } else if (!token.isNullOrEmpty()) {
            credentials.clearToken()
        }
    }

    val isSignedIn: Boolean get() = state is State.SignedIn
    val isSigningIn: Boolean get() = state is State.SigningIn

    val resolvedBaseURL: String
        get() = BaseURLDefaults.parse(baseURLString) ?: BaseURLDefaults.HOST

    val credentialSummaryKey: String
        get() = if (session == null) "connection.credential.missing" else "connection.credential.stored"

    val isThrottled: Boolean
        get() {
            val until = blockedUntil ?: return false
            return until.isAfter(Instant.now())
        }

    val throttleRemainingSeconds: Int
        get() {
            val until = blockedUntil ?: return 0
            val diff = until.toEpochMilli() - Instant.now().toEpochMilli()
            return if (diff <= 0L) 0 else ceil(diff / 1000.0).toInt()
        }

    val canSubmit: Boolean
        get() = username.trim().isNotEmpty() && password.isNotEmpty() && !isSigningIn && !isThrottled

    val expiresAt: Instant? get() = session?.expiresAt

    suspend fun signIn(): Boolean {
        val url = BaseURLDefaults.parse(baseURLString)
        if (url == null) {
            state = State.Failed(APIError.InvalidConfiguration)
            return false
        }
        val name = username.trim()
        if (name.isEmpty() || password.isEmpty()) {
            state = State.Failed(APIError.Unauthorized)
            return false
        }
        if (isThrottled) return false

        state = State.SigningIn
        val client = makeClient(url)

        return try {
            val newSession = client.login(username = name, password = password)
            credentials.store(newSession.token)
            credentials.store(newSession.expiresAt)

            preferences.baseURLString = url
            baseURLString = url
            session = AuthSession(
                token = newSession.token,
                expiresAt = newSession.expiresAt,
                userName = newSession.userName.ifEmpty { name }
            )
            password = ""
            blockedUntil = null
            state = State.SignedIn
            onScopeChanged()
            refreshProfile()
            true
        } catch (error: APIError) {
            if (error.isTooManyAttempts) {
                blockedUntil = Instant.now().plusSeconds(5 * 60L)
            }
            state = State.Failed(error)
            false
        } catch (e: Exception) {
            state = State.Failed(APIError.Transport(e.localizedMessage ?: e.message.orEmpty()))
            false
        }
    }

    suspend fun validateStoredSession() {
        val current = session
        if (current == null) {
            state = State.SignedOut
            return
        }
        if (current.isExpired()) {
            clearSession()
            state = State.SignedOut
            return
        }
        val client = makeClient(resolvedBaseURL)
        try {
            client.channels(limit = 1)
            state = State.SignedIn
            refreshProfile()
        } catch (error: APIError) {
            if (error == APIError.Unauthorized) {
                clearSession()
                state = State.SignedOut
            } else {
                state = State.SignedIn
            }
        } catch (_: Exception) {
            state = State.SignedIn
        }
    }

    suspend fun signOut() {
        val client = makeClient(resolvedBaseURL)
        runCatching { client.logout() }
        clearSession()
        username = ""
        password = ""
        state = State.SignedOut
    }

    fun handleUnauthorized() {
        clearSession()
        state = State.SignedOut
    }

    private fun clearSession() {
        credentials.clearToken()
        session = null
        profile = null
        capabilities = UserCapabilities.UNKNOWN
        onScopeChanged()
    }

    suspend fun refreshProfile() {
        val currentToken = session?.token ?: return
        val client = makeClient(resolvedBaseURL)
        try {
            val (fetchedProfile, fetchedCaps) = client.me()
            if (session?.token != currentToken) return
            profile = fetchedProfile
            capabilities = fetchedCaps
        } catch (e: APIError) {
            if (e == APIError.Unauthorized) handleUnauthorized()
        } catch (_: Exception) {
            // 离线时不踢回登录页
        }
    }

    suspend fun loadCaptchaConfig(): CaptchaConfig? {
        val client = makeClient(resolvedBaseURL)
        return runCatching { client.captchaConfig() }.getOrNull()
    }

    suspend fun requestEmailCode(
        email: String,
        purpose: String = "register",
        captchaToken: String? = null
    ): EmailCodeFailure? {
        val trimmed = email.trim()
        if (trimmed.isEmpty()) return EmailCodeFailure.EMPTY_EMAIL
        val client = makeClient(resolvedBaseURL)
        return try {
            when (val outcome = client.requestEmailCode(trimmed, purpose, captchaToken)) {
                EmailCodeOutcome.Sent -> null
                is EmailCodeOutcome.Rejected -> outcome.failure
            }
        } catch (_: Exception) {
            EmailCodeFailure("offline", "", null, 0)
        }
    }

    suspend fun register(
        nickname: String,
        email: String,
        password: String,
        passwordConfirm: String,
        inviteCode: String,
        captchaToken: String? = null,
        emailCode: String? = null
    ): RegistrationError? {
        val url = BaseURLDefaults.parse(baseURLString)
            ?: return RegistrationError("invalid_configuration", "")
        if (isRegistering) return RegistrationError("busy", "")
        isRegistering = true
        val client = makeClient(url)
        return try {
            when (
                val outcome = client.register(
                    nickname = nickname.trim(),
                    email = email.trim(),
                    password = password,
                    passwordConfirm = passwordConfirm,
                    inviteCode = inviteCode.trim().ifEmpty { null },
                    captchaToken = captchaToken,
                    emailCode = emailCode?.trim()?.ifEmpty { null }
                )
            ) {
                is APIClient.RegisterOutcome.Rejected -> outcome.error
                is APIClient.RegisterOutcome.Success -> {
                    credentials.store(outcome.session.token)
                    credentials.store(outcome.session.expiresAt)
                    preferences.baseURLString = url
                    baseURLString = url
                    session = AuthSession(
                        token = outcome.session.token,
                        expiresAt = outcome.session.expiresAt,
                        userName = outcome.profile.name
                    )
                    profile = outcome.profile
                    capabilities = outcome.capabilities
                    state = State.SignedIn
                    onScopeChanged()
                    null
                }
            }
        } catch (error: APIError) {
            RegistrationError(error.errorCode?.rawValue ?: "unknown", "")
        } catch (_: Exception) {
            RegistrationError("offline", "")
        } finally {
            isRegistering = false
        }
    }

    suspend fun updateNickname(name: String): Boolean {
        val client = makeClient(resolvedBaseURL)
        return try {
            val (updated, caps) = client.updateNickname(name.trim())
            profile = updated
            capabilities = caps
            true
        } catch (_: Exception) {
            false
        }
    }

    suspend fun changePassword(current: String, new: String, confirm: String, emailCode: String): APIError? {
        val client = makeClient(resolvedBaseURL)
        return try {
            client.changePassword(current, new, confirm, emailCode)
            null
        } catch (e: APIError) {
            e
        } catch (e: Exception) {
            APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        }
    }

    fun resetError() {
        if (state is State.Failed) {
            state = if (session == null) State.SignedOut else State.SignedIn
        }
    }
}
