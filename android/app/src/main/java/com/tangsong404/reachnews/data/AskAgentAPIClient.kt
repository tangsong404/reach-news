package com.tangsong404.reachnews.data

import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.AskAgent
import com.tangsong404.reachnews.domain.AskAgentBootstrap
import com.tangsong404.reachnews.domain.AskAgentEventPage
import com.tangsong404.reachnews.domain.AskAgentMessageReceipt
import com.tangsong404.reachnews.domain.AskAgentState
import com.tangsong404.reachnews.domain.AskClearReceipt
import com.tangsong404.reachnews.domain.AskContextArchiveList
import com.tangsong404.reachnews.domain.AskDecisionReceipt
import com.tangsong404.reachnews.domain.AskRestoreReceipt
import com.tangsong404.reachnews.domain.AskSaveReceipt
import com.tangsong404.reachnews.domain.AskSnapshot
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

class AskAgentAPIClient(
    val baseURL: String,
    private val credentials: CredentialProviding,
    private val transport: HttpTransporting = OkHttpTransport()
) {
    private val json = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
    }

    @Serializable
    private data class EnqueueBody(
        val message: String,
        val requestId: String,
        val sourceBriefId: String? = null
    )

    @Serializable
    private data class UpdatePromptBody(
        val prompt: String,
        val expectedVersion: Int
    )

    @Serializable
    private data class ContextRequestBody(
        val requestId: String,
        val expectedConversationId: String,
        val name: String? = null
    )

    @Serializable
    private data class DecisionBody(
        val decision: String,
        val expectedVersion: Int,
        val requestId: String,
        val answer: String? = null
    )

    suspend fun bootstrap(): AskAgentBootstrap =
        request(path = "/api/v1/ask", query = listOf("limit" to "100"))

    suspend fun context(conversationID: String, after: Int = 0): AskSnapshot =
        request(
            path = "/api/v1/ask/conversations/$conversationID",
            query = listOf("after" to after.toString(), "limit" to "100")
        )

    suspend fun enqueue(text: String, requestID: String, sourceBriefID: String? = null): AskAgentMessageReceipt {
        val body = json.encodeToString(EnqueueBody(message = text, requestId = requestID, sourceBriefId = sourceBriefID))
        return request(
            path = "/api/v1/ask/messages",
            method = "POST",
            body = body,
            extraHeaders = mapOf("Idempotency-Key" to requestID)
        )
    }

    suspend fun agent(): AskAgent =
        request(path = "/api/v1/ask/agent")

    suspend fun updatePrompt(prompt: String, expectedVersion: Int): AskAgent {
        val body = json.encodeToString(UpdatePromptBody(prompt = prompt, expectedVersion = expectedVersion))
        return request(path = "/api/v1/ask/agent", method = "PATCH", body = body)
    }

    suspend fun state(): AskAgentState =
        request(path = "/api/v1/ask/state")

    suspend fun statusEvents(after: Int): AskAgentEventPage =
        request(
            path = "/api/v1/ask/events",
            query = listOf("after" to after.toString(), "limit" to "100")
        )

    suspend fun archives(after: String? = null): AskContextArchiveList {
        val query = buildList {
            add("limit" to "50")
            if (after != null) add("after" to after)
        }
        return request(path = "/api/v1/ask/snapshots", query = query)
    }

    suspend fun save(name: String, requestID: String, expectedConversationID: String): AskSaveReceipt {
        val body = json.encodeToString(
            ContextRequestBody(
                requestId = requestID,
                expectedConversationId = expectedConversationID,
                name = name.ifEmpty { null }
            )
        )
        return request(
            path = "/api/v1/ask/snapshots",
            method = "POST",
            body = body,
            extraHeaders = mapOf("Idempotency-Key" to requestID)
        )
    }

    suspend fun clear(requestID: String, expectedConversationID: String): AskClearReceipt {
        val body = json.encodeToString(ContextRequestBody(requestId = requestID, expectedConversationId = expectedConversationID))
        return request(
            path = "/api/v1/ask/clear",
            method = "POST",
            body = body,
            extraHeaders = mapOf("Idempotency-Key" to requestID)
        )
    }

    suspend fun archive(name: String, requestID: String, expectedConversationID: String): AskSaveReceipt {
        val body = json.encodeToString(
            ContextRequestBody(
                requestId = requestID,
                expectedConversationId = expectedConversationID,
                name = name.ifEmpty { null }
            )
        )
        return request(
            path = "/api/v1/ask/archive",
            method = "POST",
            body = body,
            extraHeaders = mapOf("Idempotency-Key" to requestID)
        )
    }

    suspend fun restore(snapshotID: String, requestID: String, expectedConversationID: String): AskRestoreReceipt {
        val body = json.encodeToString(ContextRequestBody(requestId = requestID, expectedConversationId = expectedConversationID))
        return request(
            path = "/api/v1/ask/snapshots/$snapshotID/restore",
            method = "POST",
            body = body,
            extraHeaders = mapOf("Idempotency-Key" to requestID)
        )
    }

    suspend fun cancelExecution(executionID: String, requestID: String) {
        val body = """{"requestId":"$requestID"}"""
        request<kotlinx.serialization.json.JsonElement>(
            path = "/api/v1/ask/executions/$executionID/cancel",
            method = "POST",
            body = body,
            extraHeaders = mapOf("Idempotency-Key" to requestID)
        )
    }

    suspend fun decideProposal(
        proposalID: String,
        decision: String,
        expectedVersion: Int,
        requestID: String,
        answer: String? = null
    ): AskDecisionReceipt {
        val body = json.encodeToString(
            DecisionBody(
                decision = decision,
                expectedVersion = expectedVersion,
                requestId = requestID,
                answer = answer
            )
        )
        return request(
            path = "/api/v1/ask/proposals/$proposalID/decision",
            method = "POST",
            body = body,
            extraHeaders = mapOf("Idempotency-Key" to requestID)
        )
    }

    private suspend inline fun <reified T> request(
        path: String,
        method: String = "GET",
        body: String? = null,
        query: List<Pair<String, String>> = emptyList(),
        extraHeaders: Map<String, String> = emptyMap()
    ): T {
        val token = credentials.token()
        if (token.isNullOrEmpty()) throw APIError.Unauthorized
        val parsed = baseURL.toHttpUrlOrNull() ?: throw APIError.InvalidConfiguration
        val urlBuilder = parsed.newBuilder()
        val cleanPath = path.trimStart('/')
        if (cleanPath.isNotEmpty()) urlBuilder.addPathSegments(cleanPath)
        query.forEach { (k, v) -> urlBuilder.addQueryParameter(k, v) }

        val headers = linkedMapOf(
            "Authorization" to "Bearer $token",
            "Accept" to "application/json",
            "Cache-Control" to "no-store"
        )
        if (body != null) headers["Content-Type"] = "application/json"
        headers.putAll(extraHeaders)

        val response = transport.send(
            HttpRequestData(
                url = urlBuilder.build().toString(),
                method = method,
                headers = headers,
                body = body
            )
        )
        if (response.statusCode !in 200..299) {
            if (response.statusCode == 401) throw APIError.Unauthorized
            if (response.statusCode == 404) throw APIError.NotFound
            throw APIError.Server("HTTP ${response.statusCode}")
        }
        return try {
            json.decodeFromString<T>(response.body)
        } catch (_: Exception) {
            throw APIError.DecodingFailed
        }
    }
}
