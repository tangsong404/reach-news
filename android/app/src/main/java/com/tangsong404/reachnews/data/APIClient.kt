package com.tangsong404.reachnews.data

import com.tangsong404.reachnews.data.dto.AskRequestBody
import com.tangsong404.reachnews.data.dto.AskResponseDTO
import com.tangsong404.reachnews.data.dto.AskTurnDTO
import com.tangsong404.reachnews.data.dto.AvatarUploadResponseDTO
import com.tangsong404.reachnews.data.dto.BriefDTO
import com.tangsong404.reachnews.data.dto.CaptchaConfigDTO
import com.tangsong404.reachnews.data.dto.ChangePasswordRequest
import com.tangsong404.reachnews.data.dto.ChannelDTO
import com.tangsong404.reachnews.data.dto.ChannelPatchBody
import com.tangsong404.reachnews.data.dto.CollectorSkillDTO
import com.tangsong404.reachnews.data.dto.ConnectorCredentialBody
import com.tangsong404.reachnews.data.dto.ConnectorCredentialDeleteDTO
import com.tangsong404.reachnews.data.dto.ConnectorCredentialsDTO
import com.tangsong404.reachnews.data.dto.ConnectorDTO
import com.tangsong404.reachnews.data.dto.ConnectorKeyDTO
import com.tangsong404.reachnews.data.dto.CreateChannelBody
import com.tangsong404.reachnews.data.dto.CursorDTO
import com.tangsong404.reachnews.data.dto.DeleteChannelResponseDTO
import com.tangsong404.reachnews.data.dto.EmailCodeFailureEnvelope
import com.tangsong404.reachnews.data.dto.EmailCodeRequest
import com.tangsong404.reachnews.data.dto.ErrorEnvelope
import com.tangsong404.reachnews.data.dto.ForkChannelBody
import com.tangsong404.reachnews.data.dto.HealthDTO
import com.tangsong404.reachnews.data.dto.LoginRequest
import com.tangsong404.reachnews.data.dto.LoginResponseDTO
import com.tangsong404.reachnews.data.dto.LogoutResponseDTO
import com.tangsong404.reachnews.data.dto.MaterialDTO
import com.tangsong404.reachnews.data.dto.MeResponseDTO
import com.tangsong404.reachnews.data.dto.OKResponseDTO
import com.tangsong404.reachnews.data.dto.PageEnvelope
import com.tangsong404.reachnews.data.dto.RegisterRequest
import com.tangsong404.reachnews.data.dto.RunDTO
import com.tangsong404.reachnews.data.dto.SettingsDTO
import com.tangsong404.reachnews.data.dto.SubscribeBody
import com.tangsong404.reachnews.data.dto.SubscriptionColorBody
import com.tangsong404.reachnews.data.dto.SubscriptionDTO
import com.tangsong404.reachnews.data.dto.UnsubscribeResponseDTO
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.AskReply
import com.tangsong404.reachnews.domain.AskRole
import com.tangsong404.reachnews.domain.AskTurn
import com.tangsong404.reachnews.domain.AuthSession
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.CaptchaConfig
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.ChannelChanges
import com.tangsong404.reachnews.domain.CollectorSkill
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.ConnectorCredentialChange
import com.tangsong404.reachnews.domain.ConnectorCredentials
import com.tangsong404.reachnews.domain.ConnectorKey
import com.tangsong404.reachnews.domain.CursorPayload
import com.tangsong404.reachnews.domain.EmailCodeFailure
import com.tangsong404.reachnews.domain.EmailCodeOutcome
import com.tangsong404.reachnews.domain.Material
import com.tangsong404.reachnews.domain.Page
import com.tangsong404.reachnews.domain.Pagination
import com.tangsong404.reachnews.domain.PollingBaseline
import com.tangsong404.reachnews.domain.RegistrationError
import com.tangsong404.reachnews.domain.Run
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.domain.UserCapabilities
import com.tangsong404.reachnews.domain.UserProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.FilterOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.ConnectException
import java.net.InetAddress
import java.net.Socket
import java.net.SocketAddress
import java.net.SocketTimeoutException
import java.net.URI
import java.net.UnknownHostException
import java.time.Instant
import java.util.UUID
import java.util.concurrent.TimeUnit
import javax.net.SocketFactory

// MARK: - 传输协议

data class HttpRequestData(
    val url: String,
    val method: String,
    val headers: Map<String, String>,
    val body: String? = null
)

data class HttpResponseData(
    val statusCode: Int,
    val body: String
)

interface HttpTransporting {
    suspend fun send(request: HttpRequestData): HttpResponseData
}

internal class SplitClientHelloSocketFactory : SocketFactory() {
    private val delegate = getDefault()

    override fun createSocket(): Socket = wrap(delegate.createSocket())
    override fun createSocket(host: String?, port: Int): Socket = wrap(delegate.createSocket(host, port))
    override fun createSocket(host: String?, port: Int, localHost: InetAddress?, localPort: Int): Socket =
        wrap(delegate.createSocket(host, port, localHost, localPort))
    override fun createSocket(host: InetAddress?, port: Int): Socket = wrap(delegate.createSocket(host, port))
    override fun createSocket(address: InetAddress?, port: Int, localAddress: InetAddress?, localPort: Int): Socket =
        wrap(delegate.createSocket(address, port, localAddress, localPort))

    private fun wrap(raw: Socket): Socket {
        runCatching { raw.tcpNoDelay = true }
        return object : Socket() {
            private val splitOut by lazy {
                val inner = raw.getOutputStream()
                object : FilterOutputStream(inner) {
                    private var firstHandshake = true

                    override fun write(b: ByteArray, off: Int, len: Int) {
                        if (firstHandshake && len > 10 && b[off] == 0x16.toByte()) {
                            firstHandshake = false
                            out.write(b, off, 5)
                            out.flush()
                            try { Thread.sleep(10) } catch (_: InterruptedException) {}
                            out.write(b, off + 5, len - 5)
                            out.flush()
                        } else {
                            out.write(b, off, len)
                        }
                    }

                    override fun write(b: Int) {
                        out.write(b)
                    }
                }
            }

            override fun connect(endpoint: SocketAddress?) = raw.connect(endpoint).also {
                runCatching { raw.tcpNoDelay = true }
            }
            override fun connect(endpoint: SocketAddress?, timeout: Int) = raw.connect(endpoint, timeout).also {
                runCatching { raw.tcpNoDelay = true }
            }
            override fun bind(bindpoint: SocketAddress?) = raw.bind(bindpoint)
            override fun getInetAddress(): InetAddress? = raw.inetAddress
            override fun getLocalAddress(): InetAddress = raw.localAddress
            override fun getPort(): Int = raw.port
            override fun getLocalPort(): Int = raw.localPort
            override fun getRemoteSocketAddress(): SocketAddress? = raw.remoteSocketAddress
            override fun getLocalSocketAddress(): SocketAddress? = raw.localSocketAddress
            override fun getInputStream(): InputStream = raw.getInputStream()
            override fun getOutputStream(): OutputStream = splitOut
            override fun setTcpNoDelay(on: Boolean) { raw.tcpNoDelay = on }
            override fun getTcpNoDelay(): Boolean = raw.tcpNoDelay
            override fun setSoTimeout(timeout: Int) { raw.soTimeout = timeout }
            override fun getSoTimeout(): Int = raw.soTimeout
            override fun isConnected(): Boolean = raw.isConnected
            override fun isBound(): Boolean = raw.isBound
            override fun isClosed(): Boolean = raw.isClosed
            override fun close() = raw.close()
        }
    }
}

class OkHttpTransport(
    private val client: OkHttpClient = OkHttpClient.Builder()
        .socketFactory(SplitClientHelloSocketFactory())
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .writeTimeout(20, TimeUnit.SECONDS)
        .build()
) : HttpTransporting {
    private val jsonMediaType = "application/json; charset=utf-8".toMediaType()

    override suspend fun send(request: HttpRequestData): HttpResponseData = withContext(Dispatchers.IO) {
        val builder = Request.Builder().url(request.url)
        request.headers.forEach { (k, v) -> builder.header(k, v) }
        val requestBody = request.body?.toRequestBody(jsonMediaType)
        when (request.method.uppercase()) {
            "GET" -> builder.get()
            "POST" -> builder.post(requestBody ?: "".toRequestBody(null))
            "PATCH" -> builder.patch(requestBody ?: "".toRequestBody(null))
            "DELETE" -> builder.delete(requestBody)
            else -> builder.method(request.method, requestBody)
        }

        try {
            client.newCall(builder.build()).execute().use { response ->
                HttpResponseData(
                    statusCode = response.code,
                    body = response.body?.string().orEmpty()
                )
            }
        } catch (e: UnknownHostException) {
            throw APIError.Offline
        } catch (e: ConnectException) {
            throw APIError.Offline
        } catch (e: SocketTimeoutException) {
            throw APIError.Offline
        } catch (e: IOException) {
            throw APIError.Offline
        } catch (e: APIError) {
            throw e
        } catch (e: Exception) {
            throw APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        }
    }
}

// MARK: - 端点

sealed class Endpoint {
    data object Health : Endpoint()
    data object Login : Endpoint()
    data object Logout : Endpoint()
    data class Channels(val cursor: String? = null, val limit: Int = Pagination.DEFAULT_LIMIT, val discover: Boolean = false) : Endpoint()
    data object CreateChannel : Endpoint()
    data class ChannelById(val id: String) : Endpoint()
    data class Briefs(val channelID: String, val cursor: String? = null, val limit: Int = Pagination.DEFAULT_LIMIT) : Endpoint()
    data class BriefById(val id: String) : Endpoint()
    data class MaterialById(val briefID: String, val materialID: String) : Endpoint()
    data class Runs(val channelID: String, val cursor: String? = null, val limit: Int = Pagination.DEFAULT_LIMIT) : Endpoint()
    data class RunById(val id: String) : Endpoint()
    data class AskHistory(val briefID: String, val cursor: String? = null, val limit: Int = Pagination.DEFAULT_LIMIT) : Endpoint()
    data class Ask(val briefID: String) : Endpoint()
    data class Cursor(val since: Instant? = null) : Endpoint()
    data class AllBriefs(val cursor: String? = null, val limit: Int = Pagination.DEFAULT_LIMIT) : Endpoint()
    data class Connectors(val cursor: String? = null, val limit: Int = Pagination.DEFAULT_LIMIT) : Endpoint()
    data class ConnectorCredentialStatus(val id: String) : Endpoint()
    data class ConnectorCredentialUpdate(val id: String) : Endpoint()
    data class ConnectorCredentialDelete(val id: String, val key: String) : Endpoint()
    data class CollectorSkills(val cursor: String? = null, val limit: Int = Pagination.MAX_LIMIT) : Endpoint()
    data class Subscribe(val channelID: String) : Endpoint()
    data class Fork(val channelID: String) : Endpoint()
    data object Settings : Endpoint()
    data object Register : Endpoint()
    data object Me : Endpoint()
    data object MePassword : Endpoint()
    data object Avatar : Endpoint()
    data object CaptchaConfigEndpoint : Endpoint()
    data object EmailCode : Endpoint()
    data object ResetPassword : Endpoint()

    val path: String
        get() = when (this) {
            Health -> "/health"
            Login -> "/api/v1/login"
            Logout -> "/api/v1/logout"
            is Channels, CreateChannel -> "/api/v1/channels"
            is ChannelById -> "/api/v1/channels/$id"
            is Briefs -> "/api/v1/channels/$channelID/briefs"
            is BriefById -> "/api/v1/briefs/$id"
            is MaterialById -> "/api/v1/briefs/$briefID/items/$materialID"
            is Runs -> "/api/v1/channels/$channelID/runs"
            is RunById -> "/api/v1/runs/$id"
            is AskHistory -> "/api/v1/briefs/$briefID/ask"
            is Ask -> "/api/v1/briefs/$briefID/ask"
            is Cursor -> "/api/v1/cursor"
            is AllBriefs -> "/api/v1/briefs"
            is Connectors -> "/api/v1/connectors"
            is ConnectorCredentialStatus -> "/api/v1/connectors/$id/credentials"
            is ConnectorCredentialUpdate -> "/api/v1/connectors/$id/credentials"
            is ConnectorCredentialDelete -> "/api/v1/connectors/$id/credentials/$key"
            is CollectorSkills -> "/api/v1/collector-skills"
            is Subscribe -> "/api/v1/channels/$channelID/subscribe"
            is Fork -> "/api/v1/channels/$channelID/fork"
            Settings -> "/api/v1/settings"
            Register -> "/api/v1/register"
            Me -> "/api/v1/me"
            MePassword -> "/api/v1/me/password"
            Avatar -> "/api/v1/me/avatar"
            CaptchaConfigEndpoint -> "/api/v1/auth/captcha"
            EmailCode -> "/api/v1/auth/email-code"
            ResetPassword -> "/api/v1/auth/reset-password"
        }

    val queryItems: List<Pair<String, String>>
        get() = when (this) {
            is Channels -> buildList {
                addAll(Pagination.queryItems(cursor, limit))
                if (discover) add("discover" to "1")
            }
            is CollectorSkills -> Pagination.queryItems(cursor, limit)
            is Connectors -> Pagination.queryItems(cursor, limit)
            is AskHistory -> Pagination.queryItems(cursor, limit)
            is Briefs -> Pagination.queryItems(cursor, limit)
            is Runs -> Pagination.queryItems(cursor, limit)
            is AllBriefs -> Pagination.queryItems(cursor, limit)
            is Cursor -> listOf("since" to PollingBaseline.sinceString(since))
            else -> emptyList()
        }

    val requiresAuthorization: Boolean
        get() = when (this) {
            Health, Login, Register, CaptchaConfigEndpoint, EmailCode, ResetPassword -> false
            else -> true
        }
}

// MARK: - API 客户端

class APIClient(
    val baseURL: String,
    private val transport: HttpTransporting = OkHttpTransport(),
    private val credentials: CredentialProviding,
    private val onUnauthorized: (() -> Unit)? = null
) {
    private val json = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
    }

    fun withBaseURL(url: String): APIClient =
        APIClient(baseURL = url, transport = transport, credentials = credentials, onUnauthorized = onUnauthorized)

    fun withCredentials(credentials: CredentialProviding): APIClient =
        APIClient(baseURL = baseURL, transport = transport, credentials = credentials, onUnauthorized = onUnauthorized)

    fun withUnauthorizedHandler(handler: () -> Unit): APIClient =
        APIClient(baseURL = baseURL, transport = transport, credentials = credentials, onUnauthorized = handler)

    suspend fun health(): HealthDTO = get(Endpoint.Health)

    suspend fun login(username: String, password: String): AuthSession {
        val body = json.encodeToString(LoginRequest(username = username, password = password))
        val dto: LoginResponseDTO = send(Endpoint.Login, method = "POST", body = body)
        return dto.toSession()
    }

    sealed class RegisterOutcome {
        data class Success(
            val session: AuthSession,
            val profile: UserProfile,
            val capabilities: UserCapabilities
        ) : RegisterOutcome()
        data class Rejected(val error: RegistrationError) : RegisterOutcome()
    }

    suspend fun register(
        nickname: String,
        email: String,
        password: String,
        passwordConfirm: String,
        inviteCode: String?,
        captchaToken: String? = null,
        emailCode: String? = null
    ): RegisterOutcome {
        val body = json.encodeToString(
            RegisterRequest(
                nickname = nickname,
                email = email,
                password = password,
                passwordConfirm = passwordConfirm,
                inviteCode = inviteCode,
                captchaToken = captchaToken,
                emailCode = emailCode
            )
        )
        val request = makeRequest(Endpoint.Register, method = "POST", body = body)
        val response = transport.send(request)
        if (response.statusCode !in 200..299) {
            val envelope = runCatching { json.decodeFromString<ErrorEnvelope>(response.body) }.getOrNull()
            if (envelope != null && envelope.error.code.isNotEmpty()) {
                return RegisterOutcome.Rejected(RegistrationError(envelope.error.code, envelope.error.message))
            }
            if (response.statusCode == 401) throw APIError.Unauthorized
            throw APIError.Server("HTTP ${response.statusCode}")
        }
        val dto = runCatching { json.decodeFromString<LoginResponseDTO>(response.body) }.getOrNull()
            ?: throw APIError.DecodingFailed
        val session = dto.toSession()
        val profile = dto.user?.toDomain() ?: throw APIError.DecodingFailed
        return RegisterOutcome.Success(session, profile, dto.capabilities?.toDomain() ?: UserCapabilities.UNKNOWN)
    }

    suspend fun me(): Pair<UserProfile, UserCapabilities> {
        val dto: MeResponseDTO = get(Endpoint.Me)
        return dto.toProfile() to (dto.capabilities?.toDomain() ?: UserCapabilities.UNKNOWN)
    }

    suspend fun updateNickname(name: String): Pair<UserProfile, UserCapabilities> {
        val body = json.encodeToString(mapOf("name" to name))
        val dto: MeResponseDTO = send(Endpoint.Me, method = "PATCH", body = body)
        return dto.toProfile() to (dto.capabilities?.toDomain() ?: UserCapabilities.UNKNOWN)
    }

    suspend fun changePassword(current: String, new: String, confirm: String, emailCode: String) {
        val body = json.encodeToString(ChangePasswordRequest(current, new, confirm, emailCode))
        send<OKResponseDTO>(Endpoint.MePassword, method = "POST", body = body)
    }

    suspend fun captchaConfig(): CaptchaConfig {
        val dto: CaptchaConfigDTO = get(Endpoint.CaptchaConfigEndpoint)
        return dto.toDomain()
    }

    suspend fun requestEmailCode(email: String, purpose: String, captchaToken: String?): EmailCodeOutcome {
        val body = json.encodeToString(EmailCodeRequest(email = email, purpose = purpose, captchaToken = captchaToken))
        val request = makeRequest(Endpoint.EmailCode, method = "POST", body = body)
        val response = transport.send(request)
        if (response.statusCode in 200..299) return EmailCodeOutcome.Sent
        val decoded = runCatching { json.decodeFromString<EmailCodeFailureEnvelope>(response.body) }.getOrNull()
        return EmailCodeOutcome.Rejected(
            EmailCodeFailure(
                code = decoded?.error?.code ?: "unknown",
                message = decoded?.error?.message.orEmpty(),
                retryAfterSeconds = decoded?.retryAfterSeconds,
                statusCode = response.statusCode
            )
        )
    }

    suspend fun collectorSkills(): List<CollectorSkill> {
        var cursor: String? = null
        val seen = mutableSetOf<String>()
        val items = mutableListOf<CollectorSkill>()
        do {
            val envelope: PageEnvelope<CollectorSkillDTO> = get(Endpoint.CollectorSkills(cursor, Pagination.MAX_LIMIT))
            items.addAll(envelope.items.map { it.toDomain() })
            cursor = Pagination.sanitizedCursor(envelope.nextCursor)
            if (cursor != null && !seen.add(cursor)) break
        } while (cursor != null)
        return items
    }

    suspend fun logout() {
        send<LogoutResponseDTO>(Endpoint.Logout, method = "POST", body = null)
    }

    suspend fun channels(
        cursor: String? = null,
        limit: Int = Pagination.DEFAULT_LIMIT,
        discover: Boolean = false
    ): Page<Channel> {
        val envelope: PageEnvelope<ChannelDTO> = get(Endpoint.Channels(cursor, limit, discover))
        return Page(
            items = envelope.items.map { it.toDomain() },
            nextCursor = Pagination.sanitizedCursor(envelope.nextCursor)
        )
    }

    suspend fun channel(id: String): Channel {
        val dto: ChannelDTO = get(Endpoint.ChannelById(id))
        return dto.toDomain()
    }

    suspend fun briefs(
        channelID: String,
        cursor: String? = null,
        limit: Int = Pagination.DEFAULT_LIMIT
    ): Page<Brief> {
        val envelope: PageEnvelope<BriefDTO> = get(Endpoint.Briefs(channelID, cursor, limit))
        return Page(
            items = envelope.items.map { it.toDomain() },
            nextCursor = Pagination.sanitizedCursor(envelope.nextCursor)
        )
    }

    suspend fun brief(id: String): Brief {
        val dto: BriefDTO = get(Endpoint.BriefById(id))
        return dto.toDomain()
    }

    suspend fun material(briefID: String, materialID: String): Material {
        val dto: MaterialDTO = get(Endpoint.MaterialById(briefID, materialID))
        return dto.toDomain() ?: throw APIError.DecodingFailed
    }

    suspend fun runs(
        channelID: String,
        cursor: String? = null,
        limit: Int = Pagination.DEFAULT_LIMIT
    ): Page<Run> {
        val envelope: PageEnvelope<RunDTO> = get(Endpoint.Runs(channelID, cursor, limit))
        return Page(
            items = envelope.items.map { it.toDomain() },
            nextCursor = Pagination.sanitizedCursor(envelope.nextCursor)
        )
    }

    suspend fun run(id: String): Run {
        val dto: RunDTO = get(Endpoint.RunById(id))
        return dto.toDomain()
    }

    suspend fun allBriefs(
        cursor: String? = null,
        limit: Int = Pagination.DEFAULT_LIMIT
    ): Page<Brief> {
        val envelope: PageEnvelope<BriefDTO> = get(Endpoint.AllBriefs(cursor, limit))
        return Page(
            items = envelope.items.map { it.toDomain() },
            nextCursor = Pagination.sanitizedCursor(envelope.nextCursor)
        )
    }

    suspend fun createChannel(
        name: String,
        prompt: String,
        tone: String,
        schedule: Schedule,
        collectorSkillIDs: List<String>,
        enabled: Boolean = true
    ): Channel {
        val body = json.encodeToString(
            CreateChannelBody(
                name = name,
                prompt = prompt,
                tone = tone,
                schedule = schedule.toApiPayload(),
                collectorSkillIds = collectorSkillIDs.distinct().sorted(),
                enabled = enabled
            )
        )
        val dto: ChannelDTO = send(Endpoint.CreateChannel, method = "POST", body = body)
        return dto.toDomain()
    }

    suspend fun settings(): SettingsDTO = get(Endpoint.Settings)

    suspend fun deleteChannel(id: String): String {
        val dto: DeleteChannelResponseDTO = send(Endpoint.ChannelById(id), method = "DELETE", body = null)
        return dto.id
    }

    suspend fun connectors(
        cursor: String? = null,
        limit: Int = Pagination.DEFAULT_LIMIT
    ): Page<Connector> {
        val envelope: PageEnvelope<ConnectorDTO> = get(Endpoint.Connectors(cursor, limit))
        return Page(
            items = envelope.items.map { it.toDomain() },
            nextCursor = Pagination.sanitizedCursor(envelope.nextCursor)
        )
    }

    suspend fun connectorCredentials(id: String): ConnectorCredentials {
        val dto: ConnectorCredentialsDTO = get(Endpoint.ConnectorCredentialStatus(id))
        return dto.toDomain()
    }

    suspend fun saveConnectorCredential(id: String, key: String, value: String): ConnectorKey {
        val parsed = baseURL.toHttpUrlOrNull() ?: throw APIError.InvalidConfiguration
        if (!parsed.isHttps) throw APIError.InvalidConfiguration
        val body = json.encodeToString(ConnectorCredentialBody(key = key, value = value))
        val dto: ConnectorKeyDTO = send(Endpoint.ConnectorCredentialUpdate(id), method = "POST", body = body)
        return dto.toDomain()
    }

    suspend fun deleteConnectorCredential(id: String, key: String): ConnectorCredentialChange {
        val dto: ConnectorCredentialDeleteDTO = send(
            Endpoint.ConnectorCredentialDelete(id = id, key = key),
            method = "DELETE",
            body = null
        )
        return dto.toDomain()
    }

    suspend fun subscribe(channelID: String, color: String): SubscriptionDTO {
        val body = json.encodeToString(SubscribeBody(color = color))
        return send(Endpoint.Subscribe(channelID), method = "POST", body = body)
    }

    suspend fun updateSubscriptionColor(channelID: String, color: String): Channel {
        val body = json.encodeToString(SubscriptionColorBody(color = color))
        val dto: ChannelDTO = send(Endpoint.Subscribe(channelID), method = "PATCH", body = body)
        return dto.toDomain()
    }

    suspend fun unsubscribe(channelID: String) {
        send<UnsubscribeResponseDTO>(Endpoint.Subscribe(channelID), method = "DELETE", body = null)
    }

    suspend fun forkChannel(id: String, name: String? = null): Channel {
        val body = json.encodeToString(ForkChannelBody(name = name))
        val dto: ChannelDTO = send(Endpoint.Fork(id), method = "POST", body = body)
        return dto.toDomain()
    }

    suspend fun cursor(since: Instant?): CursorPayload {
        val dto: CursorDTO = get(Endpoint.Cursor(since))
        return dto.toDomain()
    }

    suspend fun askHistory(
        briefID: String,
        cursor: String? = null,
        limit: Int = Pagination.DEFAULT_LIMIT
    ): Page<AskTurn> {
        val envelope: PageEnvelope<AskTurnDTO> = get(Endpoint.AskHistory(briefID, cursor, limit))
        return Page(
            items = envelope.items.map { it.toDomain() },
            nextCursor = Pagination.sanitizedCursor(envelope.nextCursor)
        )
    }

    suspend fun ask(briefID: String, message: String): AskReply {
        val body = json.encodeToString(AskRequestBody(message = message))
        val dto: AskResponseDTO = send(Endpoint.Ask(briefID), method = "POST", body = body)
        return AskReply(
            turn = AskTurn(
                id = UUID.randomUUID().toString(),
                role = AskRole.ASSISTANT,
                message = dto.answer,
                createdAt = Instant.now()
            ),
            citedItemIDs = dto.citedItemIds.orEmpty(),
            isDeterministic = dto.deterministic ?: false
        )
    }

    suspend fun patchChannel(id: String, changes: ChannelChanges): Channel {
        val body = json.encodeToString(ChannelPatchBody(changes))
        val dto: ChannelDTO = send(Endpoint.ChannelById(id), method = "PATCH", body = body)
        return dto.toDomain()
    }

    private suspend inline fun <reified T> get(endpoint: Endpoint): T =
        send(endpoint, method = "GET", body = null)

    private suspend inline fun <reified T> send(
        endpoint: Endpoint,
        method: String,
        body: String?
    ): T {
        val request = makeRequest(endpoint, method, body)
        val response = try {
            transport.send(request)
        } catch (e: APIError) {
            throw e
        } catch (e: Exception) {
            throw APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        }

        if (response.statusCode !in 200..299) {
            val envelope = runCatching {
                json.decodeFromString<ErrorEnvelope>(response.body)
            }.getOrNull()
            if (envelope != null) {
                val normalized = envelope.normalized
                if (endpoint.requiresAuthorization &&
                    (response.statusCode == 401 || normalized == APIError.Unauthorized)
                ) {
                    onUnauthorized?.invoke()
                }
                throw normalized
            }
            if (response.statusCode == 401) {
                if (endpoint.requiresAuthorization) onUnauthorized?.invoke()
                throw APIError.Unauthorized
            }
            if (response.statusCode == 404) throw APIError.NotFound
            throw APIError.Server("HTTP ${response.statusCode}")
        }

        return try {
            json.decodeFromString<T>(response.body)
        } catch (_: Exception) {
            throw APIError.DecodingFailed
        }
    }

    private fun makeRequest(endpoint: Endpoint, method: String, body: String?): HttpRequestData {
        val parsed = baseURL.toHttpUrlOrNull() ?: throw APIError.InvalidConfiguration
        val urlBuilder = parsed.newBuilder()
        val cleanPath = endpoint.path.trimStart('/')
        if (cleanPath.isNotEmpty()) {
            urlBuilder.addPathSegments(cleanPath)
        }
        endpoint.queryItems.forEach { (k, v) ->
            urlBuilder.addQueryParameter(k, v)
        }

        val headers = linkedMapOf<String, String>()
        headers["Accept"] = "application/json"
        if (body != null) {
            headers["Content-Type"] = "application/json"
        }
        if (endpoint.requiresAuthorization) {
            val token = credentials.token()
            if (token.isNullOrEmpty()) throw APIError.Unauthorized
            headers["Authorization"] = "Bearer $token"
        }

        return HttpRequestData(
            url = urlBuilder.build().toString(),
            method = method,
            headers = headers,
            body = body
        )
    }
}

// MARK: - 基础地址

object BaseURLDefaults {
    const val HOST = "https://reachapi.niuma.art"

    fun parse(raw: String): String? {
        val trimmed = raw.trim().trimEnd('/')
        if (trimmed.isEmpty()) return null
        val withScheme = if (trimmed.contains("://")) trimmed else "https://$trimmed"
        val uri = runCatching { URI(withScheme) }.getOrNull() ?: return null
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "https" && scheme != "http") return null
        if (uri.host.isNullOrEmpty()) return null
        return withScheme
    }
}
