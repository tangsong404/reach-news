package com.tangsong404.reachnews.ask

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test

/** Offline UI tests: no production URL, credentials, real model or remote side effects. */
class AskUiTest {
    @get:Rule val compose = createComposeRule()
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private fun resource(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }
    private fun store(): AskStore {
        val fixture = Json.parseToJsonElement(resource("ask-agent-v3.json")).jsonObject
        val bootstrap = fixture.rows("cases").flatMap { it.rows("steps") }.first { it.text("responseType") == "AgentBootstrap" }.objectAt("response")
        val page = JsonObject(bootstrap.objectAt("context") + ("state" to bootstrap.getValue("state")))
        val transport = object : AskTransport {
            override suspend fun request(method: String, path: List<String>, query: Map<String,String>, body: JsonObject?, requestId: String?, expectedStatus: Int): JsonElement {
                check(method == "GET") { "unexpected_UI_mutation" }
                return when {
                    path.last() == "ask" -> bootstrap
                    path.last() == "snapshots" -> buildJsonObject { put("items", JsonArray(emptyList())); put("hasMore", false); put("nextCursor", JsonNull) }
                    path.contains("conversations") -> page
                    else -> error("unmatched_offline_request")
                }
            }
        }
        val journal = object : AskJournal { private var pending: JsonObject? = null; override fun read() = pending; override fun write(record: JsonObject?) { pending = record } }
        return AskStore("offline-ui", AskApi(transport, AskWire(resource("ask-agent-v3.schema.json"))), journal).also { runBlocking { it.refresh() } }
    }
    @Test fun identitySingleTapOpensManagement() {
        val store = store()
        compose.setContent { MaterialTheme { AskChatScreen(store) } }
        compose.onNodeWithTag("ask-identity").performClick()
        compose.onNodeWithTag("ask-management").assertIsDisplayed()
        compose.onNodeWithText("个人说明").assertIsDisplayed()
    }
    @Test fun identitySingleTapWhileInputFocusedOpensManagement() {
        val store = store()
        compose.setContent { MaterialTheme { AskChatScreen(store) } }
        compose.onNodeWithTag("ask-input").performTextInput("草稿")
        compose.onNodeWithTag("ask-identity").performClick()
        compose.onNodeWithTag("ask-management").assertIsDisplayed()
    }
    @Test fun clearRequiresExplicitConfirmationAndCancelKeepsContext() {
        val store = store(); val before = store.scope()
        compose.setContent { MaterialTheme { AskChatScreen(store) } }
        compose.onNodeWithTag("ask-identity").performClick()
        compose.onNodeWithTag("ask-clear").performClick()
        compose.onNodeWithText("存档并清空").assertIsDisplayed()
        compose.onNodeWithText("直接清空").assertIsDisplayed()
        compose.onNodeWithText("取消").performClick()
        assertEquals(before, store.scope())
    }
    @Test fun dotsAreInsideContentWidthBubbleInBothThemes() {
        val dark = mutableStateOf(false)
        compose.setContent { MaterialTheme(colorScheme = if (dark.value) darkColorScheme() else lightColorScheme()) { AskStatusBubble("running") } }
        repeat(2) {
            val bubble = compose.onNodeWithTag("ask-status-bubble", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            val dots = compose.onNodeWithTag("ask-reply-dots", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            assertTrue(bubble.contains(dots.topLeft) && bubble.contains(dots.bottomRight))
            compose.runOnIdle { dark.value = true }
        }
    }
    @Test fun waitingApprovalAndCompletedDoNotShowTyping() {
        val phase = mutableStateOf("waiting_approval")
        compose.setContent { MaterialTheme { AskStatusBubble(phase.value) } }
        compose.onNodeWithTag("ask-reply-dots").assertDoesNotExist()
        compose.runOnIdle { phase.value = "completed" }
        compose.onNodeWithTag("ask-reply-dots").assertDoesNotExist()
    }
}
