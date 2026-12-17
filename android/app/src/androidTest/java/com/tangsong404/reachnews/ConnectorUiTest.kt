package com.tangsong404.reachnews

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.tangsong404.reachnews.app.AppEnvironment
import com.tangsong404.reachnews.app.LocalAppEnvironment
import com.tangsong404.reachnews.app.LocalAppLocale
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.data.AskAgentAPIClient
import com.tangsong404.reachnews.data.ChannelColorStoring
import com.tangsong404.reachnews.data.CredentialProviding
import com.tangsong404.reachnews.data.HttpRequestData
import com.tangsong404.reachnews.data.HttpResponseData
import com.tangsong404.reachnews.data.HttpTransporting
import com.tangsong404.reachnews.data.PreferencesStoring
import com.tangsong404.reachnews.data.SavedBriefsStoring
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.ChannelKind
import com.tangsong404.reachnews.domain.MissedReason
import com.tangsong404.reachnews.domain.Run
import com.tangsong404.reachnews.domain.RunState
import com.tangsong404.reachnews.domain.RunTrigger
import com.tangsong404.reachnews.domain.Schedule
import com.tangsong404.reachnews.features.ask.AskAgentHomeView
import com.tangsong404.reachnews.features.channels.ChannelCard
import com.tangsong404.reachnews.features.connectors.ConnectorSettingsScreen
import com.tangsong404.reachnews.state.AskAgentStore
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.util.Locale

class ConnectorUiTest {
    @get:Rule
    val compose = createComposeRule()

    private class UiTransport(
        private val handler: (HttpRequestData) -> HttpResponseData
    ) : HttpTransporting {
        override suspend fun send(request: HttpRequestData): HttpResponseData = handler(request)
    }

    private class UiCredentials : CredentialProviding {
        override fun token(): String? = "ui-token"
        override fun store(token: String) {}
        override fun clearToken() {}
        override fun expiresAt(): Instant? = null
        override fun store(expiresAt: Instant) {}
    }

    private class UiPreferences : PreferencesStoring {
        override var baseURLString: String = "https://reachapi.niuma.art"
        override var languagePreference: String = "system"
        override var lastSeenAt: Instant? = null
    }

    private class UiChannelColors : ChannelColorStoring {
        override val assignments: Map<String, Int> = emptyMap()
        override fun setColorIndex(index: Int, forChannelID: String) {}
        override fun colorIndex(forChannelID: String): Int? = null
        override fun remove(channelID: String) {}
    }

    private class UiSavedBriefs : SavedBriefsStoring {
        override val savedBriefIDs: Set<String> = emptySet()
        override fun toggle(briefID: String): Set<String> = emptySet()
    }

    private fun makeEnvironment(transport: HttpTransporting): AppEnvironment {
        val credentials = UiCredentials()
        return AppEnvironment(
            baseClient = APIClient(
                baseURL = "https://reachapi.niuma.art",
                transport = transport,
                credentials = credentials
            ),
            credentials = credentials,
            preferences = UiPreferences(),
            savedStorage = UiSavedBriefs(),
            channelColorStorage = UiChannelColors()
        )
    }

    private fun directoryJSON(configured: Boolean): String {
        val state = if (configured) "true" else "false"
        return """{"items":[
            {"id":"skl_x","name":"x-research","kind":"skill","description":"","iconUrl":null,"version":"v1","keys":[{"key":"X_COOKIE","configured":$state}],"connected":$state},
            {"id":"skl_dev","name":"dev-news","kind":"skill","description":"","iconUrl":null,"version":"v1","keys":[],"connected":true}
        ],"nextCursor":null}"""
    }

    private fun detailJSON(configured: Boolean): String {
        val state = if (configured) "true" else "false"
        return """{"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":$state}]}"""
    }

    private fun waitForTag(tag: String) {
        compose.waitUntil(10_000) {
            compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
    }

    private fun waitForTagAbsent(tag: String) {
        compose.waitUntil(10_000) {
            compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isEmpty()
        }
    }

    @Test
    fun connectorListDetailSavesAndUnbinds() {
        var configured = false
        val transport = UiTransport { request ->
            val path = request.url.substringAfter("reachapi.niuma.art")
            when {
                request.method == "GET" && path == "/api/v1/connectors/skl_x/credentials" ->
                    HttpResponseData(200, detailJSON(configured))
                request.method == "POST" && path == "/api/v1/connectors/skl_x/credentials" -> {
                    configured = true
                    HttpResponseData(200, """{"key":"X_COOKIE","configured":true}""")
                }
                request.method == "DELETE" && path == "/api/v1/connectors/skl_x/credentials/X_COOKIE" -> {
                    configured = false
                    HttpResponseData(200, """{"key":"X_COOKIE","configured":false,"changed":true}""")
                }
                request.method == "GET" && path.startsWith("/api/v1/connectors") ->
                    HttpResponseData(200, directoryJSON(configured))
                else -> HttpResponseData(404, """{"error":{"code":"not_found","message":"unexpected"}}""")
            }
        }
        val env = makeEnvironment(transport)
        compose.setContent {
            CompositionLocalProvider(
                LocalAppEnvironment provides env,
                LocalAppLocale provides Locale.SIMPLIFIED_CHINESE
            ) {
                MaterialTheme {
                    ConnectorSettingsScreen(store = env.connectors, onBack = {})
                }
            }
        }

        waitForTag("connector_row_skl_x")
        compose.onNodeWithTag("connector_row_skl_dev", useUnmergedTree = true).assertIsDisplayed()
        compose.onNodeWithTag("connector_connect_skl_dev", useUnmergedTree = true).assertDoesNotExist()
        compose.onNodeWithTag("connector_connect_skl_x", useUnmergedTree = true).performClick()

        waitForTag("connector_credential_input_X_COOKIE")
        compose.onNodeWithTag("connector_credential_save", useUnmergedTree = true).assertIsNotEnabled()
        compose.onNodeWithTag("connector_credential_input_X_COOKIE", useUnmergedTree = true)
            .performTextInput("auth_token=a; ct0=b")
        compose.onNodeWithTag("connector_credential_save", useUnmergedTree = true).performClick()

        waitForTag("connector_row_skl_x")
        compose.onNodeWithTag("connector_connect_skl_x", useUnmergedTree = true).assertDoesNotExist()
        compose.onNodeWithTag("connector_row_skl_x", useUnmergedTree = true).performClick()

        waitForTag("connector_key_unbind_X_COOKIE")
        compose.onNodeWithTag("connector_credential_input_X_COOKIE", useUnmergedTree = true).assertExists()
        compose.onNodeWithTag("connector_key_unbind_X_COOKIE", useUnmergedTree = true).performClick()

        waitForTag("connector_unbind_confirm")
        compose.onNodeWithTag("connector_unbind_confirm", useUnmergedTree = true).performClick()
        waitForTagAbsent("connector_key_unbind_X_COOKIE")
    }

    @Test
    fun connectorWithTwoKeysShowsBothCredentialInputsTogether() {
        val directory = """{"items":[
            {"id":"skl_two","name":"two-keys","kind":"skill","description":"","iconUrl":null,"version":"v1",
             "keys":[{"key":"A_COOKIE","configured":false},{"key":"B_COOKIE","configured":false}],"connected":false}
        ],"nextCursor":null}"""
        val detail = """{"id":"skl_two","name":"two-keys",
            "keys":[{"key":"A_COOKIE","configured":false},{"key":"B_COOKIE","configured":false}]}"""
        val transport = UiTransport { request ->
            val path = request.url.substringAfter("reachapi.niuma.art")
            when {
                request.method == "GET" && path == "/api/v1/connectors/skl_two/credentials" ->
                    HttpResponseData(200, detail)
                request.method == "GET" && path.startsWith("/api/v1/connectors") ->
                    HttpResponseData(200, directory)
                else -> HttpResponseData(404, """{"error":{"code":"not_found","message":"unexpected"}}""")
            }
        }
        val env = makeEnvironment(transport)
        compose.setContent {
            CompositionLocalProvider(
                LocalAppEnvironment provides env,
                LocalAppLocale provides Locale.SIMPLIFIED_CHINESE
            ) {
                MaterialTheme {
                    ConnectorSettingsScreen(store = env.connectors, onBack = {})
                }
            }
        }

        waitForTag("connector_row_skl_two")
        compose.onNodeWithTag("connector_connect_skl_two", useUnmergedTree = true).performClick()
        waitForTag("connector_credential_input_A_COOKIE")
        compose.onNodeWithTag("connector_credential_input_B_COOKIE", useUnmergedTree = true).assertExists()
    }

    @Test
    fun askHeaderSettingsEntryOpensConnectorList() {
        val bootstrap = """{"protocolVersion":2,"capabilities":{},
            "agent":{"id":"agt_ui","userId":"usr_ui","activeConversationId":"cnv_ui"},
            "state":{"agentId":"agt_ui"}}"""
        val transport = UiTransport { request ->
            val path = request.url.substringAfter("reachapi.niuma.art")
            when {
                request.method == "GET" && path.startsWith("/api/v1/ask") ->
                    HttpResponseData(200, bootstrap)
                request.method == "GET" && path.startsWith("/api/v1/connectors") ->
                    HttpResponseData(200, directoryJSON(false))
                else -> HttpResponseData(404, """{"error":{"code":"not_found","message":"unexpected"}}""")
            }
        }
        val env = makeEnvironment(transport)
        val store = AskAgentStore(
            AskAgentAPIClient(
                baseURL = "https://reachapi.niuma.art",
                credentials = UiCredentials(),
                transport = transport
            )
        )
        compose.setContent {
            CompositionLocalProvider(
                LocalAppEnvironment provides env,
                LocalAppLocale provides Locale.SIMPLIFIED_CHINESE
            ) {
                MaterialTheme {
                    AskAgentHomeView(store = store, isRoot = true)
                }
            }
        }

        waitForTag("ask_connector_settings")
        compose.onNodeWithTag("ask_connector_settings", useUnmergedTree = true).assertIsDisplayed()
        compose.onNodeWithTag("ask_connector_settings", useUnmergedTree = true).performClick()
        waitForTag("connector_row_skl_x")
    }

    @Test
    fun channelCardShowsConnectorStatusAndRunFailureConnectEntry() {
        val transport = UiTransport { request ->
            val path = request.url.substringAfter("reachapi.niuma.art")
            when {
                request.method == "GET" && path.startsWith("/api/v1/connectors") ->
                    HttpResponseData(200, directoryJSON(false))
                else -> HttpResponseData(404, """{"error":{"code":"not_found","message":"unexpected"}}""")
            }
        }
        val env = makeEnvironment(transport)
        runBlocking { env.connectors.load() }
        assertEquals(1, env.connectors.unconfiguredConnectors(listOf("skl_x", "skl_dev")).size)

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
            collectorSkillIDs = listOf("skl_x")
        )
        val run = Run(
            id = "run_1",
            channelID = "chn_x",
            state = RunState.FAILED,
            trigger = RunTrigger.MANUAL,
            startedAt = Instant.EPOCH,
            finishedAt = Instant.EPOCH,
            missedReason = MissedReason.Unknown("尚未连接「x-research」：请在客户端填写 X_COOKIE 后重试"),
            createdAt = Instant.EPOCH
        )
        var opened: String? = null
        compose.setContent {
            CompositionLocalProvider(
                LocalAppEnvironment provides env,
                LocalAppLocale provides Locale.SIMPLIFIED_CHINESE
            ) {
                MaterialTheme {
                    ChannelCard(
                        channel = channel,
                        run = run,
                        isPending = false,
                        colorIndex = null,
                        onToggle = {},
                        onConfigureConnector = { opened = it },
                        onClick = {}
                    )
                }
            }
        }

        waitForTag("channel_connector_connect_skl_x")
        compose.onNodeWithTag("channel_run_failure_chn_x", useUnmergedTree = true).assertIsDisplayed()
        compose.onNodeWithTag("channel_run_go_connect_chn_x", useUnmergedTree = true).assertIsDisplayed()
        compose.onNodeWithTag("channel_connector_connect_skl_x", useUnmergedTree = true).performClick()
        assertEquals("skl_x", opened)
    }
}
