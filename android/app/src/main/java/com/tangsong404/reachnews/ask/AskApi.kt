package com.tangsong404.reachnews.ask

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

class AskFailure(val code: String, val httpStatus: Int = 0) : Exception(code)

interface AskTransport {
    suspend fun request(method: String, path: List<String>, query: Map<String, String> = emptyMap(), body: JsonObject? = null, requestId: String? = null, expectedStatus: Int = 200): JsonElement
}

/** No cookies, redirects or disk cache: credentials never follow another host. */
class HttpAskTransport(baseUrl: String, private val token: String, private val onUnauthorized: () -> Unit = {}) : AskTransport {
    private val base: HttpUrl = baseUrl.toHttpUrl().also {
        require(it.scheme == "https" && it.username.isEmpty() && it.password.isEmpty()) { "https_required" }
        require(token.isNotBlank() && token.none { c -> c.isISOControl() })
    }
    val identity: String = MessageDigest.getInstance("SHA-256").digest((base.toString() + "\u0000" + token).toByteArray()).joinToString("") { "%02x".format(it) }
    private val client = OkHttpClient.Builder().followRedirects(false).followSslRedirects(false)
        .connectTimeout(20, TimeUnit.SECONDS).readTimeout(40, TimeUnit.SECONDS).callTimeout(45, TimeUnit.SECONDS).build()
    override suspend fun request(method: String, path: List<String>, query: Map<String, String>, body: JsonObject?, requestId: String?, expectedStatus: Int): JsonElement = withContext(Dispatchers.IO) {
        val url = base.newBuilder().encodedPath("/").query(null).fragment(null).apply {
            path.forEach { segment -> require(segment.isNotBlank() && segment !in setOf(".", "..") && segment.none { it.isISOControl() }); addPathSegment(segment) }
            query.forEach { (k,v) -> addQueryParameter(k,v) }
        }.build()
        val request = Request.Builder().url(url).header("Authorization", "Bearer $token").header("Accept", "application/json").header("Cache-Control", "no-store").apply {
            requestId?.let { header("Idempotency-Key", it) }
            method(method, body?.toString()?.toRequestBody("application/json".toMediaType()))
        }.build()
        val response = client.newCall(request).execute()
        response.use {
            if (it.code == 401) { onUnauthorized(); throw AskFailure("unauthorized", 401) }
            val stream = it.body?.byteStream() ?: throw AskFailure("empty_response")
            val output = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val count = stream.read(buffer)
                if (count < 0) break
                if (output.size() + count > 8 * 1024 * 1024) throw AskFailure("response_too_large")
                output.write(buffer, 0, count)
            }
            val status = it.code
            val value = runCatching { Json.parseToJsonElement(output.toByteArray().decodeToString()) }.getOrElse { throw AskFailure("protocol_mismatch", status) }
            if (status !in 200..299) throw AskFailure((value as? JsonObject)?.get("error")?.jsonObject?.get("code")?.jsonPrimitive?.content ?: "request_failed", status)
            if (status != expectedStatus) throw AskFailure("protocol_mismatch", status)
            value
        }
    }
}

class AskApi(private val transport: AskTransport, private val wire: AskWire) {
    private val root = listOf("api", "v1", "ask")
    private suspend fun get(path: List<String>, kind: String, query: Map<String,String> = emptyMap()) = wire.validate(transport.request("GET", root + path, query), kind)
    suspend fun bootstrap() = get(emptyList(), "AgentBootstrap", mapOf("limit" to "100"))
    suspend fun profile() = get(listOf("agent"), "Agent")
    suspend fun state() = get(listOf("state"), "AgentState")
    suspend fun context(id: String, cursors: AskCursors = AskCursors()) = get(listOf("conversations", id), "ContextSnapshot", cursors.query())
    suspend fun events(after: Long): JsonObject {
        require(after in 0..9_007_199_254_740_991L)
        return get(listOf("events"), "AgentEventPage", mapOf("after" to "$after", "limit" to "100"))
    }
    suspend fun archives(after: String? = null): JsonObject {
        require(after?.none { it.isISOControl() } != false)
        return get(listOf("snapshots"), "SnapshotList", mapOf("limit" to "50") + (after?.let { mapOf("after" to it) } ?: emptyMap()))
    }
    suspend fun archiveDetail(id: String) = get(listOf("snapshots", id), "SnapshotDetail")
    suspend fun updatePrompt(prompt: String, version: Long): JsonObject {
        require(prompt.length <= 20_000 && version in 1..9_007_199_254_740_991L)
        return wire.validate(transport.request("PATCH", root + "agent", body = buildJsonObject { put("prompt", prompt); put("expectedVersion", version) }), "Agent")
    }
    suspend fun enqueue(text: String, requestId: String, sourceBriefId: String?): JsonObject {
        require(text.isNotBlank() && text.length <= 20_000); requireKey(requestId)
        require(sourceBriefId == null || sourceBriefId.isNotBlank() && sourceBriefId.none { it.isISOControl() })
        return wire.validate(transport.request("POST", root + "messages", body = buildJsonObject {
            put("message", text); put("requestId", requestId); put("sourceBriefId", sourceBriefId?.let(::JsonPrimitive) ?: JsonNull)
        }, requestId = requestId, expectedStatus = 202), "AgentMessageReceipt")
    }
    suspend fun contextOperation(operation: String, requestId: String, expectedConversation: String, name: String = "", snapshotId: String? = null): JsonObject {
        requireKey(requestId); require(expectedConversation.isNotBlank())
        require(name.length <= 240 && name.none { it.isISOControl() || Character.getType(it) == Character.FORMAT.toInt() })
        val (path,kind) = when (operation) {
            "save" -> listOf("snapshots") to "SaveReceipt"
            "clear" -> listOf("clear") to "ClearReceipt"
            "archive" -> listOf("archive") to "SaveReceipt"
            "restore" -> listOf("snapshots", requireNotNull(snapshotId), "restore") to "RestoreReceipt"
            else -> throw IllegalArgumentException("unsupported_operation")
        }
        return wire.validate(transport.request("POST", root + path, body = buildJsonObject {
            put("requestId", requestId); put("expectedConversationId", expectedConversation)
            if (operation in setOf("save", "archive")) put("name", name)
        }, requestId = requestId, expectedStatus = if (operation in setOf("save", "archive")) 201 else 200), kind)
    }
    suspend fun decide(conversationId: String, proposalId: String, decision: String, version: Long, requestId: String): JsonObject {
        require(decision in setOf("approve", "reject") && version > 0); requireKey(requestId)
        return wire.validate(transport.request("POST", root + listOf("conversations", conversationId, "proposals", proposalId, "decision"), body = buildJsonObject {
            put("decision", decision); put("expectedVersion", version); put("requestId", requestId)
        }, requestId = requestId, expectedStatus = 202), "DecisionReceipt")
    }
    private fun requireKey(key: String) { require(key.isNotBlank() && key.length <= 128 && key.none { it.isISOControl() }) }
}
