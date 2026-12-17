package com.tangsong404.reachnews

import com.tangsong404.reachnews.app.AppEnvironment
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.data.HttpResponseData
import com.tangsong404.reachnews.data.dto.ConnectorCredentialBody
import com.tangsong404.reachnews.data.dto.ConnectorCredentialsDTO
import com.tangsong404.reachnews.data.dto.ConnectorDTO
import com.tangsong404.reachnews.data.dto.ErrorEnvelope
import com.tangsong404.reachnews.data.dto.PageEnvelope
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.APIErrorCode
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.ChannelKind
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.ConnectorKey
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.features.channels.ChannelConnectorFailureMatcher
import com.tangsong404.reachnews.state.ChannelStore
import com.tangsong404.reachnews.state.ConnectorStore
import java.time.Instant
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ConnectorTests {
    private val json = Json { ignoreUnknownKeys = true }

    private fun errorBody(code: String, message: String): String =
        """{"error":{"code":"$code","message":"$message"}}"""

    private fun directoryJSON(configured: Boolean, connected: Boolean): String =
        """{"items":[{"id":"skl_x","name":"x-research","kind":"skill","description":"X research","iconUrl":null,"version":"v1","keys":[{"key":"X_COOKIE","configured":$configured},{"key":"HEYBOX_COOKIE","configured":true}],"connected":$connected}],"nextCursor":null}"""

    private fun detailJSON(configured: Boolean): String =
        """{"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":$configured},{"key":"HEYBOX_COOKIE","configured":true}]}"""

    private fun makeEnvironment(transport: StubTransport): AppEnvironment {
        val credentials = InMemoryCredentials()
        val preferences = InMemoryPreferences()
        return AppEnvironment(
            baseClient = APIClient(
                baseURL = "https://reachapi.niuma.art",
                transport = transport,
                credentials = credentials
            ),
            credentials = credentials,
            preferences = preferences,
            savedStorage = InMemorySavedBriefs(),
            channelColorStorage = InMemoryChannelColors()
        )
    }

    @Test
    fun connectorCatalogFixtureDecodesMetadataAndConnectedRules() {
        val envelope = json.decodeFromString<PageEnvelope<ConnectorDTO>>(Fixture.text("connectors"))
        val connectors = envelope.items.map { it.toDomain() }

        assertEquals("3", envelope.nextCursor)
        val x = connectors.first { it.id == "skl_x" }
        assertEquals("x-research", x.name)
        assertEquals("skill", x.kind)
        assertEquals("X research collector", x.description)
        assertEquals("abc123", x.version)
        assertNull(x.iconURLPath)
        assertEquals(listOf(ConnectorKey("X_COOKIE", false)), x.keys)
        assertFalse(x.connected)
        assertTrue(x.hasKeys)
        assertTrue(x.requiresConnection)

        val dev = connectors.first { it.id == "skl_dev" }
        assertEquals("https://reachapi.niuma.art/icons/dev.svg", dev.iconURLPath)
        assertTrue(dev.connected)
        assertFalse(dev.hasKeys)
        assertFalse(dev.requiresConnection)

        val finance = connectors.first { it.id == "skl_fin" }
        assertEquals(2, finance.keys.size)
        assertTrue(finance.connected)
        assertFalse(finance.requiresConnection)

        assertTrue(Connector(id = "no-keys", name = "No Keys", keys = emptyList()).connected)
        assertTrue(
            Connector(
                id = "all",
                name = "All",
                keys = listOf(ConnectorKey("A", true), ConnectorKey("B", true))
            ).connected
        )
        assertFalse(
            Connector(
                id = "partial",
                name = "Partial",
                keys = listOf(ConnectorKey("A", true), ConnectorKey("B", false))
            ).connected
        )

        val inconsistent = json.decodeFromString<ConnectorDTO>(
            """{"id":"x","name":"x","connected":true,"keys":[{"key":"K","configured":false}]}"""
        ).toDomain()
        assertFalse(inconsistent.connected)
    }

    @Test
    fun connectorCredentialDetailAndDeleteDTOsDecode() {
        val detail = json.decodeFromString<ConnectorCredentialsDTO>(
            Fixture.text("connector-credentials")
        ).toDomain()
        assertEquals("skl_x", detail.id)
        assertEquals("x-research", detail.name)
        assertEquals(2, detail.keys.size)
        assertTrue(detail.keys.first { it.key == "X_COOKIE" }.configured.not())
        assertTrue(detail.keys.first { it.key == "HEYBOX_COOKIE" }.configured)
        assertFalse(detail.connected)
        assertTrue(detail.requiresConnection)

        val deleted = json.decodeFromString<com.tangsong404.reachnews.data.dto.ConnectorCredentialDeleteDTO>(
            """{"key":"X_COOKIE","configured":false,"changed":true}"""
        ).toDomain()
        assertEquals("X_COOKIE", deleted.key)
        assertFalse(deleted.configured)
        assertTrue(deleted.changed)

        val omitted = json.decodeFromString<com.tangsong404.reachnews.data.dto.ConnectorCredentialDeleteDTO>(
            """{"key":"X_COOKIE","configured":false}"""
        ).toDomain()
        assertFalse(omitted.changed)
    }

    @Test
    fun connectorsEndpointSupportsCursorAndLimitPaging() = runTest {
        val transport = StubTransport { request ->
            when {
                request.method == "GET" && request.url.contains("cursor=1") -> HttpResponseData(
                    200,
                    """{"items":[{"id":"c2","name":"Two","keys":[],"connected":true}],"nextCursor":null}"""
                )
                request.method == "GET" && request.url.contains("/api/v1/connectors") -> HttpResponseData(
                    200,
                    """{"items":[{"id":"c1","name":"One","keys":[{"key":"K","configured":false}],"connected":false}],"nextCursor":"1"}"""
                )
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val client = TestClient.make(transport)
        val first = client.connectors(cursor = "0", limit = 20)
        assertEquals(listOf("c1"), first.items.map { it.id })
        assertEquals("1", first.nextCursor)
        assertTrue(transport.recorded[0].url.contains("limit=20"))
        assertFalse(transport.recorded[0].url.contains("cursor="))

        val second = client.connectors(cursor = first.nextCursor, limit = 20)
        assertEquals(listOf("c2"), second.items.map { it.id })
        assertNull(second.nextCursor)
        assertTrue(transport.recorded[1].url.contains("cursor=1"))
        assertTrue(transport.recorded[1].url.contains("limit=20"))
    }

    @Test
    fun connectorCredentialRequestsUseDocumentedMethodsPathsAndRawBody() = runTest {
        val rawValue = "auth_token=a; ct0=b = c"
        val transport = StubTransport { request ->
            when {
                request.method == "GET" &&
                    request.url == "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials" ->
                    HttpResponseData(200, Fixture.text("connector-credentials"))
                request.method == "POST" &&
                    request.url == "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials" ->
                    HttpResponseData(200, """{"key":"X_COOKIE","configured":true}""")
                request.method == "DELETE" &&
                    request.url == "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials/X_COOKIE" ->
                    HttpResponseData(200, """{"key":"X_COOKIE","configured":false,"changed":true}""")
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val client = TestClient.make(transport)

        val detail = client.connectorCredentials("skl_x")
        assertEquals("skl_x", detail.id)
        assertTrue(detail.requiresConnection)

        val saved = client.saveConnectorCredential("skl_x", "X_COOKIE", rawValue)
        assertEquals("X_COOKIE", saved.key)
        assertTrue(saved.configured)

        val removed = client.deleteConnectorCredential("skl_x", "X_COOKIE")
        assertEquals("X_COOKIE", removed.key)
        assertFalse(removed.configured)
        assertTrue(removed.changed)

        assertEquals(3, transport.recorded.size)
        val get = transport.recorded[0]
        assertEquals("GET", get.method)
        assertEquals(
            "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials",
            get.url
        )
        assertTrue(get.headers["Authorization"] == "Bearer tok_test")

        val post = transport.recorded[1]
        assertEquals("POST", post.method)
        assertEquals(
            "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials",
            post.url
        )
        assertEquals("application/json", post.headers["Content-Type"])
        val body = json.parseToJsonElement(post.body!!).jsonObject
        assertEquals("X_COOKIE", body["key"]!!.jsonPrimitive.content)
        assertEquals(rawValue, body["value"]!!.jsonPrimitive.content)

        val delete = transport.recorded[2]
        assertEquals("DELETE", delete.method)
        assertEquals(
            "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials/X_COOKIE",
            delete.url
        )
        assertNull(delete.body)
    }

    @Test
    fun connectorErrorCodesMapAndPreserveServerMessages() {
        val expectedCodes = mapOf(
            "invalid_credential" to APIErrorCode.InvalidCredential,
            "credential_not_permitted" to APIErrorCode.CredentialNotPermitted,
            "invalid_credential_key" to APIErrorCode.InvalidCredentialKey,
            "skill_disabled" to APIErrorCode.SkillDisabled,
            "skill_deleted" to APIErrorCode.SkillDeleted,
            "collector_role_required" to APIErrorCode.CollectorRoleRequired,
            "shell_entrypoint_required" to APIErrorCode.ShellEntrypointRequired,
            "collector_unavailable" to APIErrorCode.CollectorUnavailable,
            "skill_approval_required" to APIErrorCode.SkillApprovalRequired,
            "skill_not_found" to APIErrorCode.SkillNotFound,
            "method_not_allowed" to APIErrorCode.MethodNotAllowed
        )
        val entries = json.parseToJsonElement(Fixture.text("connector-errors"))
            .jsonObject["errors"]!!.jsonArray
        val seen = mutableSetOf<String>()
        for (element in entries) {
            val payload = json.decodeFromString<ErrorEnvelope.Payload>(
                element.jsonObject["error"]!!.toString()
            )
            val normalized = ErrorEnvelope(payload).normalized
            seen += payload.code
            assertEquals(expectedCodes[payload.code], normalized.errorCode)
            assertEquals(payload.message, normalized.message)
            assertEquals(payload.message, normalized.detailText)
            assertEquals(payload.code, normalized.errorCode?.rawValue)
        }
        assertEquals(expectedCodes.keys.toSet(), seen)

        val missing = json.decodeFromString<ErrorEnvelope>(
            """{"error":{"code":"skill_not_found","message":"连接器不存在"}}"""
        ).normalized
        assertTrue(missing is APIError.SkillNotFound)
        assertEquals(APIErrorCode.SkillNotFound, missing.errorCode)

        val unauthorized = json.decodeFromString<ErrorEnvelope>(
            """{"error":{"code":"unauthorized","message":"expired"}}"""
        ).normalized
        assertEquals(APIError.Unauthorized, unauthorized)
        assertNull(unauthorized.detailText)
    }

    @Test
    fun connectorUnauthorizedResponseCallsHandler() = runTest {
        var unauthorizedCalls = 0
        val client = APIClient(
            baseURL = "https://reachapi.niuma.art",
            transport = StubTransport(
                """{"error":{"code":"unauthorized","message":"expired"}}""",
                status = 401
            ),
            credentials = InMemoryCredentials()
        ).withUnauthorizedHandler { unauthorizedCalls += 1 }
        try {
            client.connectorCredentials("skl_x")
            throw AssertionError("expected unauthorized")
        } catch (error: APIError) {
            assertEquals(APIError.Unauthorized, error)
        }
        assertEquals(1, unauthorizedCalls)
    }

    @Test
    fun connectorStoreLoadsAllDirectoryPages() = runTest {
        val transport = StubTransport { request ->
            when {
                request.method == "GET" && request.url.contains("cursor=1") -> HttpResponseData(
                    200,
                    """{"items":[{"id":"c2","name":"Two","keys":[],"connected":true}],"nextCursor":null}"""
                )
                request.method == "GET" && request.url.contains("/api/v1/connectors") -> HttpResponseData(
                    200,
                    """{"items":[{"id":"c1","name":"One","keys":[{"key":"K","configured":false}],"connected":false}],"nextCursor":"1"}"""
                )
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val store = ConnectorStore(TestClient.make(transport))
        store.load()

        assertEquals(listOf("c1", "c2"), store.connectors.map { it.id })
        assertTrue(store.hasLoaded)
        assertEquals(2, transport.recorded.size)
        assertTrue(transport.recorded[0].url.contains("limit=100"))
        assertTrue(transport.recorded[1].url.contains("cursor=1"))
        assertFalse(store.connectors.first { it.id == "c1" }.connected)
    }

    @Test
    fun connectorStoreSaveKeepsValueWriteOnlyAndRefreshesState() = runTest {
        var xConfigured = false
        val secret = "auth_token=secret; ct0=hidden"
        val transport = StubTransport { request ->
            when {
                request.method == "POST" &&
                    request.url == "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials" -> {
                    xConfigured = true
                    HttpResponseData(200, """{"key":"X_COOKIE","configured":true}""")
                }
                request.method == "GET" && request.url.contains("/api/v1/connectors/skl_x/credentials") ->
                    HttpResponseData(200, detailJSON(xConfigured))
                request.method == "GET" && request.url.contains("/api/v1/connectors") ->
                    HttpResponseData(200, directoryJSON(xConfigured, xConfigured))
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val store = ConnectorStore(TestClient.make(transport))
        store.load()
        assertFalse(store.connector("skl_x")!!.connected)
        store.loadDetail("skl_x")
        assertFalse(store.detail!!.connected)

        val ok = store.saveCredential("skl_x", "X_COOKIE", secret)
        assertTrue(ok)
        assertTrue(store.connector("skl_x")!!.connected)
        assertTrue(store.detail!!.keys.first { it.key == "X_COOKIE" }.configured)

        val post = transport.recorded.first { it.method == "POST" }
        val body = json.parseToJsonElement(post.body!!).jsonObject
        assertEquals("X_COOKIE", body["key"]!!.jsonPrimitive.content)
        assertEquals(secret, body["value"]!!.jsonPrimitive.content)

        val persisted = listOf(
            store.connectors.toString(),
            store.detail.toString(),
            store.saveError?.toString().orEmpty(),
            ConnectorCredentialBody("X_COOKIE", secret).toString()
        )
        assertTrue(persisted.none { it.contains(secret) })
    }

    @Test
    fun connectorStoreUnbindUpdatesDirectoryAndDetail() = runTest {
        var xConfigured = true
        val transport = StubTransport { request ->
            when {
                request.method == "DELETE" &&
                    request.url == "https://reachapi.niuma.art/api/v1/connectors/skl_x/credentials/X_COOKIE" -> {
                    xConfigured = false
                    HttpResponseData(
                        200,
                        """{"key":"X_COOKIE","configured":false,"changed":true}"""
                    )
                }
                request.method == "GET" && request.url.contains("/api/v1/connectors/skl_x/credentials") ->
                    HttpResponseData(200, detailJSON(xConfigured))
                request.method == "GET" && request.url.contains("/api/v1/connectors") ->
                    HttpResponseData(200, directoryJSON(xConfigured, xConfigured))
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val store = ConnectorStore(TestClient.make(transport))
        store.load()
        store.loadDetail("skl_x")
        assertTrue(store.connector("skl_x")!!.connected)
        assertTrue(store.detail!!.connected)

        val ok = store.unbindCredential("skl_x", "X_COOKIE")
        assertTrue(ok)
        assertFalse(store.connector("skl_x")!!.connected)
        assertFalse(store.detail!!.connected)
        assertFalse(store.detail!!.keys.first { it.key == "X_COOKIE" }.configured)
        assertEquals(1, transport.recorded.count { it.method == "DELETE" })
    }

    @Test
    fun connectorStoreInvalidCredentialKeepsUserState() = runTest {
        val secret = "top-secret-value"
        val transport = StubTransport { request ->
            when {
                request.method == "POST" -> HttpResponseData(
                    400,
                    errorBody("invalid_credential", "值不能为空")
                )
                request.method == "GET" && request.url.contains("/api/v1/connectors/skl_x/credentials") ->
                    HttpResponseData(200, detailJSON(false))
                request.method == "GET" && request.url.contains("/api/v1/connectors") ->
                    HttpResponseData(200, directoryJSON(false, false))
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val store = ConnectorStore(TestClient.make(transport))
        store.load()
        store.loadDetail("skl_x")

        val ok = store.saveCredential("skl_x", "X_COOKIE", secret)
        assertFalse(ok)
        store.saveError?.let { error ->
            assertTrue(error is APIError.InvalidCredential)
            assertEquals("值不能为空", error.detailText)
        } ?: throw AssertionError("missing save error")
        assertEquals(1, store.connectors.size)
        assertEquals(2, store.detail!!.keys.size)
        assertFalse(store.detail!!.connected)
        assertFalse(store.connectors.toString().contains(secret))
        assertFalse(store.detail.toString().contains(secret))
    }

    @Test
    fun connectorStoreRefreshesDirectoryOnForbiddenAndRemovesOnNotFound() = runTest {
        var directoryCalls = 0
        var forbidden = true
        val transport = StubTransport { request ->
            when {
                request.method == "POST" -> HttpResponseData(
                    403,
                    errorBody("skill_disabled", "连接器已停用")
                )
                request.method == "GET" && request.url.contains("/api/v1/connectors/skl_x/credentials") ->
                    HttpResponseData(404, errorBody("skill_not_found", "连接器不存在"))
                request.method == "GET" && request.url.contains("/api/v1/connectors") -> {
                    directoryCalls += 1
                    if (!forbidden && directoryCalls > 1) {
                        HttpResponseData(200, """{"items":[],"nextCursor":null}""")
                    } else {
                        HttpResponseData(200, directoryJSON(false, false))
                    }
                }
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val store = ConnectorStore(TestClient.make(transport))
        store.load()
        assertEquals(1, store.connectors.size)

        val ok = store.saveCredential("skl_x", "X_COOKIE", "secret")
        assertFalse(ok)
        assertTrue(store.saveError is APIError.SkillDisabled)
        assertEquals("连接器已停用", store.saveError?.detailText)
        assertTrue(directoryCalls >= 2)
        assertEquals(1, store.connectors.size)

        forbidden = false
        store.loadDetail("skl_x")
        assertTrue(store.detailError is APIError.SkillNotFound)
        assertTrue(store.connectors.isEmpty())
        assertNull(store.detail)
    }

    @Test
    fun appEnvironmentClearsConnectorCacheOnBaseURLChangeAndUnauthorized() = runTest {
        var failWithUnauthorized = false
        val transport = StubTransport { request ->
            when {
                request.method == "GET" && request.url.contains("/api/v1/connectors") -> {
                    if (failWithUnauthorized) {
                        HttpResponseData(401, errorBody("unauthorized", "expired"))
                    } else {
                        HttpResponseData(200, Fixture.text("connectors"))
                    }
                }
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val env = makeEnvironment(transport)
        env.connectors.load()
        assertTrue(env.connectors.connectors.isNotEmpty())

        env.session.baseURLString = "https://other.example"
        assertTrue(env.connectors.connectors.isEmpty())
        env.connectors.load()
        assertTrue(env.connectors.connectors.isNotEmpty())
        val lastConnectorRequest = transport.recorded.last { it.method == "GET" }
        assertTrue(lastConnectorRequest.url.startsWith("https://other.example/api/v1/connectors"))

        failWithUnauthorized = true
        env.connectors.load()
        assertFalse(env.session.isSignedIn)
        assertTrue(env.connectors.connectors.isEmpty())
        assertTrue(transport.recorded.last().url.contains("/api/v1/connectors"))
    }

    @Test
    fun appEnvironmentClearsConnectorCacheOnSignOut() = runTest {
        val transport = StubTransport { request ->
            when {
                request.method == "GET" && request.url.contains("/api/v1/connectors") ->
                    HttpResponseData(200, Fixture.text("connectors"))
                request.method == "POST" && request.url.endsWith("/api/v1/logout") ->
                    HttpResponseData(200, """{"ok":true}""")
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val env = makeEnvironment(transport)
        env.connectors.load()
        assertNotNull(env.connectors.connector("skl_x"))
        env.session.signOut()
        assertFalse(env.session.isSignedIn)
        assertTrue(env.connectors.connectors.isEmpty())
    }

    @Test
    fun connectorSaveRejectsNonHttpsBaseUrl() = runTest {
        val transport = StubTransport(
            """{"key":"X_COOKIE","configured":true}""",
            status = 200
        )
        val client = APIClient(
            baseURL = "http://example.com",
            transport = transport,
            credentials = InMemoryCredentials()
        )
        val failure = runCatching {
            client.saveConnectorCredential("skl_x", "X_COOKIE", "secret-value")
        }.exceptionOrNull()
        assertEquals(APIError.InvalidConfiguration, failure)
        assertTrue(transport.recorded.isEmpty())
    }

    @Test
    fun connectorStoreUnconfiguredOnlyIncludesIncompleteKeys() = runTest {
        val payload = """{"items":[
            {"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":false},{"key":"HEYBOX_COOKIE","configured":true}],"connected":false},
            {"id":"skl_dev","name":"dev-news","keys":[],"connected":true}
        ],"nextCursor":null}"""
        val store = ConnectorStore(TestClient.make(StubTransport(payload)))
        store.load()
        assertEquals(listOf("skl_x"), store.unconfiguredConnectors(listOf("skl_x", "skl_dev", "unknown")).map { it.id })
        assertEquals(false, store.connector("skl_x")!!.connected)
        assertTrue(store.connector("skl_dev")!!.connected)
    }

    @Test
    fun connectorSingleUnconfiguredKeyOnlyWhenExactlyOneMissing() {
        assertEquals(
            "A",
            Connector(
                "x",
                "x-research",
                keys = listOf(ConnectorKey("A", false), ConnectorKey("B", true))
            ).singleUnconfiguredKey?.key
        )
        assertNull(
            Connector(
                "x",
                "x-research",
                keys = listOf(ConnectorKey("A", false), ConnectorKey("B", false))
            ).singleUnconfiguredKey
        )
        assertNull(
            Connector(
                "x",
                "x-research",
                keys = listOf(ConnectorKey("A", true))
            ).singleUnconfiguredKey
        )
    }

    @Test
    fun channelConnectorFailureMatcherIdentifiesCredentialFailuresAndTargets() {
        val channel = Channel(
            id = "chn_x",
            name = "X",
            prompt = "",
            tone = "",
            schedule = Schedule(),
            enabled = true,
            connectorIDs = emptyList(),
            connectors = emptyList(),
            lastBriefAt = null,
            kind = ChannelKind.CHANNEL,
            createdAt = Instant.EPOCH,
            updatedAt = Instant.EPOCH,
            collectorSkillIDs = listOf("skl_x", "skl_other")
        )
        val connectors = listOf(
            Connector("skl_x", "x-research", keys = listOf(ConnectorKey("X_COOKIE", false))),
            Connector("skl_other", "other", keys = emptyList())
        )

        assertTrue(ChannelConnectorFailureMatcher.isCredentialFailure("尚未连接「x-research」：请在客户端填写 X_COOKIE 后重试"))
        assertTrue(ChannelConnectorFailureMatcher.isCredentialFailure("Credential cannot be decrypted"))
        assertTrue(ChannelConnectorFailureMatcher.isCredentialFailure("采集权限或版本已改变，请重新运行"))
        assertFalse(ChannelConnectorFailureMatcher.isCredentialFailure(""))
        assertFalse(ChannelConnectorFailureMatcher.isCredentialFailure("no material"))

        assertEquals(
            "skl_x",
            ChannelConnectorFailureMatcher.connectorFor(
                "尚未连接「x-research」：请在客户端填写 X_COOKIE 后重试",
                channel,
                connectors
            )?.id
        )
        assertEquals(
            "skl_x",
            ChannelConnectorFailureMatcher.connectorFor(
                "凭据无法解密：X_COOKIE，请在客户端重新填写",
                channel,
                connectors
            )?.id
        )
        assertEquals(
            "skl_x",
            ChannelConnectorFailureMatcher.connectorFor(
                "采集权限或版本已改变，请重新运行",
                channel,
                connectors
            )?.id
        )
        assertNull(ChannelConnectorFailureMatcher.connectorFor("  ", channel, connectors))
    }

    @Test
    fun channelStoreSetEnabledReturnsResultAndRollsBack() = runTest {
        val channelJSON = """{"items":[{"id":"chn_x","name":"X","prompt":"p","tone":"","schedule":{},"enabled":true,
            "connectorIds":[],"collectorSkillIds":["skl_x"],"lastBriefAt":null,"kind":"channel",
            "createdAt":"2026-11-20T02:01:50.774Z","updatedAt":"2026-11-20T02:01:50.774Z"}],"nextCursor":null}"""
        val updatedJSON = """{"id":"chn_x","name":"X","prompt":"p","tone":"","schedule":{},"enabled":false,
            "connectorIds":[],"collectorSkillIds":["skl_x"],"lastBriefAt":null,"kind":"channel",
            "createdAt":"2026-11-20T02:01:50.774Z","updatedAt":"2026-11-20T02:01:50.774Z"}"""
        var failPatch = true
        val transport = StubTransport { request ->
            when {
                request.method == "GET" && request.url.contains("discover=1") ->
                    HttpResponseData(200, """{"items":[],"nextCursor":null}""")
                request.method == "GET" && request.url.contains("/api/v1/channels") ->
                    HttpResponseData(200, channelJSON)
                request.method == "PATCH" &&
                    request.url == "https://reachapi.niuma.art/api/v1/channels/chn_x" -> {
                    if (failPatch) {
                        HttpResponseData(403, errorBody("skill_approval_required", "connect first"))
                    } else {
                        HttpResponseData(200, updatedJSON)
                    }
                }
                else -> HttpResponseData(404, errorBody("not_found", "unexpected"))
            }
        }
        val store = ChannelStore(TestClient.make(transport))
        store.load()
        assertTrue(store.channel("chn_x")!!.enabled)

        val failed = store.setEnabled(false, "chn_x")
        assertFalse(failed)
        assertTrue(store.channel("chn_x")!!.enabled)
        assertEquals(APIErrorCode.SkillApprovalRequired, store.error?.errorCode)

        failPatch = false
        val succeeded = store.setEnabled(false, "chn_x")
        assertTrue(succeeded)
        assertFalse(store.channel("chn_x")!!.enabled)
    }
}
