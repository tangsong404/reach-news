package com.tangsong404.reachnews.ask

import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class AskWireTest {
    private fun resource(name: String) = requireNotNull(javaClass.classLoader?.getResourceAsStream(name)).bufferedReader().use { it.readText() }
    private val schema = resource("ask-agent-v3.schema.json")
    private val wire = AskWire(schema)
    private val fixtures = Json.parseToJsonElement(resource("ask-agent-v3.json")).jsonObject
    private fun responses(kind: String) = fixtures.rows("cases").flatMap { it.rows("steps") }.filter { it.text("responseType") == kind }.map { it.objectAt("response") }

    @Test fun allFormalFixtureResponsesMatchLocalContract() {
        val cases = fixtures.rows("cases")
        assertEquals(10, cases.size)
        val steps = cases.flatMap { it.rows("steps") }
        assertEquals(31, steps.size)
        for (step in steps) wire.validate(step.getValue("response"), step.text("responseType"))
    }
    @Test fun numericFinalRejectsBooleanAndMissingNullable() {
        val message = responses("AgentMessageReceipt").first().objectAt("message")
        wire.validate(message, "Message")
        assertThrows(IllegalStateException::class.java) { wire.validate(JsonObject(message + ("isFinal" to JsonPrimitive(true))), "Message") }
        assertThrows(IllegalStateException::class.java) { wire.validate(JsonObject(message - "executionId"), "Message") }
        assertThrows(IllegalStateException::class.java) { wire.validate(JsonObject(message + ("privatePrompt" to JsonPrimitive("secret"))), "Message") }
    }
    @Test fun contextCapabilitiesDoNotReuseBootstrapSet() {
        val bootstrap = responses("AgentBootstrap").first()
        assertEquals(6, bootstrap.objectAt("capabilities").size)
        assertThrows(IllegalStateException::class.java) { wire.validate(JsonObject(bootstrap + ("protocolVersion" to JsonPrimitive(2))), "AgentBootstrap") }
        val missing = JsonObject(bootstrap.objectAt("capabilities") - "personalPrompt")
        assertThrows(IllegalStateException::class.java) { wire.validate(JsonObject(bootstrap + ("capabilities" to missing)), "AgentBootstrap") }
    }
    @Test fun stateDoesNotAcceptTimestampOrPrivateFields() {
        val state = responses("AgentState").first()
        wire.validate(state, "AgentState")
        assertThrows(IllegalStateException::class.java) { wire.validate(JsonObject(state + ("timestamp" to JsonPrimitive("now"))), "AgentState") }
    }
    @Test fun cursorsRemainIndependentAndValidateRange() {
        val c = AskCursors(1,2,3,4,5,6)
        assertEquals("2", c.query()["messageAfter"])
        assertEquals("6", c.query()["artifactAfter"])
        assertThrows(IllegalArgumentException::class.java) { AskCursors(after = -1) }
    }
    @Test fun messagesPreserveIdentityAndDoNotSplitMultilineText() {
        val message = responses("AgentMessageReceipt").first().objectAt("message")
        val multiline = JsonObject(message + ("text" to JsonPrimitive("first\n\nsecond<message_break/>third")))
        val merged = mergeMessages(listOf(message), listOf(multiline), message.text("conversationId"))
        assertEquals(1, merged.size)
        assertEquals(multiline.text("text"), merged.single().text("text"))
    }
    @Test fun waitingApprovalAndTerminalStatusesAreNotTyping() {
        for (phase in listOf("waiting_approval", "completed", "failed", "cancelled", "idle")) assertFalse(statusShowsDots(phase))
        for (phase in listOf("queued", "running", "tool_running", "cancelling")) assertTrue(statusShowsDots(phase))
        assertTrue(contextIsBusy("waiting_approval"))
    }
    @Test fun quotesPreserveDraftAndNeverProduceDecisionWireFields() {
        assertEquals("> 中文🙂\n> 同意\n\nnew", quoteMessage("中文🙂\n同意", "new"))
        assertThrows(IllegalArgumentException::class.java) { quoteMessage("x".repeat(20_000), "new") }
    }
    @Test fun exportDoesNotSerializePrivateKeys() {
        val message = responses("AgentMessageReceipt").first().objectAt("message")
        val withPrivate = JsonObject(message + ("grant" to JsonPrimitive("PRIVATE_SENTINEL")))
        val output = exportMarkdown(listOf(withPrivate))
        assertFalse(output.contains("PRIVATE_SENTINEL"))
        assertTrue(output.contains(message.text("text")))
    }
    @Test fun messageApiUsesFrozenSourceAndKey() = runTest {
        val receipt = responses("AgentMessageReceipt").first()
        val calls = mutableListOf<JsonObject>()
        val transport = object : AskTransport {
            override suspend fun request(method: String, path: List<String>, query: Map<String,String>, body: JsonObject?, requestId: String?, expectedStatus: Int): JsonElement {
                assertEquals("POST", method)
                assertEquals(listOf("api", "v1", "ask", "messages"), path)
                assertEquals("stable-key", requestId)
                assertEquals(202, expectedStatus)
                calls += requireNotNull(body)
                return receipt
            }
        }
        val api = AskApi(transport, wire)
        api.enqueue("message", "stable-key", "brief-1")
        api.enqueue("message", "stable-key", "brief-1")
        assertEquals(calls.first(), calls.last())
        assertEquals(setOf("message", "requestId", "sourceBriefId"), calls.first().keys)
    }
}
