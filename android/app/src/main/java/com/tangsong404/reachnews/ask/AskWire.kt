package com.tangsong404.reachnews.ask

import kotlinx.serialization.json.*
import java.time.OffsetDateTime

/** Validate the checked-in local contract, not a permissive JSONObject coercion.
 * Implements the vocabulary used by this contract; it is not a general JSON Schema engine. */
class AskWire(schemaText: String) {
    private val schema = Json.parseToJsonElement(schemaText).jsonObject
    fun validate(value: JsonElement, definition: String): JsonObject {
        val node = schema.getValue("\$defs").jsonObject.getValue(definition).jsonObject
        check(matches(value, node)) { "protocol_mismatch: $definition" }
        return value.jsonObject
    }
    private fun matches(v: JsonElement, s: JsonObject): Boolean {
        s["\$ref"]?.let {
            val ref = it.jsonPrimitive.content
            require(ref.startsWith("#/\$defs/"))
            return matches(v, schema.getValue("\$defs").jsonObject.getValue(ref.substringAfterLast('/')).jsonObject)
        }
        if (s["const"]?.let { v != it } == true) return false
        if (s["enum"]?.jsonArray?.none { it == v } == true) return false
        s["type"]?.let { t ->
            val types = if (t is JsonArray) t.map { it.jsonPrimitive.content } else listOf(t.jsonPrimitive.content)
            if (types.none { type(v, it) }) return false
        }
        for (key in listOf("allOf", "anyOf", "oneOf")) s[key]?.let { clauses ->
            val n = clauses.jsonArray.count { matches(v, it.jsonObject) }
            if ((key == "allOf" && n != clauses.jsonArray.size) || (key == "anyOf" && n == 0) || (key == "oneOf" && n != 1)) return false
        }
        if (s["if"]?.let { matches(v, it.jsonObject) } == true && s["then"]?.let { !matches(v, it.jsonObject) } == true) return false
        if (v is JsonObject) {
            val required = s["required"]?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty()
            if (required.any { it !in v }) return false
            if (v.size < (s["minProperties"]?.jsonPrimitive?.int ?: 0)) return false
            val props = s["properties"]?.jsonObject.orEmpty()
            if (props.any { (k, node) -> v[k]?.let { !matches(it, node.jsonObject) } == true }) return false
            val extra = v.keys - props.keys
            when (val additional = s["additionalProperties"]) {
                JsonPrimitive(false) -> if (extra.isNotEmpty()) return false
                is JsonObject -> if (extra.any { !matches(v.getValue(it), additional) }) return false
                else -> Unit
            }
        }
        if (v is JsonArray) {
            if (v.size > (s["maxItems"]?.jsonPrimitive?.int ?: Int.MAX_VALUE)) return false
            if (v.size < (s["minItems"]?.jsonPrimitive?.int ?: 0)) return false
            if (s["uniqueItems"]?.jsonPrimitive?.booleanOrNull == true && v.toSet().size != v.size) return false
            if (s["items"]?.let { node -> v.any { !matches(it, node.jsonObject) } } == true) return false
        }
        if (v is JsonPrimitive && v.isString) {
            val text = v.content
            val length = text.codePointCount(0, text.length)
            if (length < (s["minLength"]?.jsonPrimitive?.int ?: 0) || length > (s["maxLength"]?.jsonPrimitive?.int ?: Int.MAX_VALUE)) return false
            if (s["pattern"]?.let { !Regex(it.jsonPrimitive.content).containsMatchIn(text) } == true) return false
            if (s["format"]?.jsonPrimitive?.content == "date-time" && runCatching { OffsetDateTime.parse(text) }.isFailure) return false
        }
        if (v is JsonPrimitive && !v.isString && v != JsonNull && v.doubleOrNull != null) {
            val n = v.double
            if (!n.isFinite() || n < (s["minimum"]?.jsonPrimitive?.double ?: -Double.MAX_VALUE) || n > (s["maximum"]?.jsonPrimitive?.double ?: Double.MAX_VALUE)) return false
        }
        return true
    }
    private fun type(v: JsonElement, t: String): Boolean = when (t) {
        "null" -> v == JsonNull
        "object" -> v is JsonObject
        "array" -> v is JsonArray
        "string" -> v is JsonPrimitive && v.isString
        "boolean" -> v is JsonPrimitive && !v.isString && v.booleanOrNull != null
        "number" -> v is JsonPrimitive && !v.isString && v.doubleOrNull?.isFinite() == true
        "integer" -> v is JsonPrimitive && !v.isString && v.doubleOrNull?.let { it.isFinite() && it % 1.0 == 0.0 && kotlin.math.abs(it) <= 9_007_199_254_740_991.0 } == true
        else -> false
    }
}

fun JsonObject.text(key: String): String = getValue(key).jsonPrimitive.content
fun JsonObject.optionalText(key: String): String? = get(key)?.takeUnless { it == JsonNull }?.jsonPrimitive?.content
fun JsonObject.number(key: String): Long = getValue(key).jsonPrimitive.long
fun JsonObject.flag(key: String): Boolean = getValue(key).jsonPrimitive.boolean
fun JsonObject.objectAt(key: String): JsonObject = getValue(key).jsonObject
fun JsonObject.rows(key: String): List<JsonObject> = getValue(key).jsonArray.map { it.jsonObject }

/** Six separate monotonic pagination spaces; no cursor is borrowed from Agent events. */
data class AskCursors(
    val after: Long = 0, val messageAfter: Long = 0, val executionAfter: Long = 0,
    val activityAfter: Long = 0, val proposalAfter: Long = 0, val artifactAfter: Long = 0
) {
    init { require(values().all { it in 0..9_007_199_254_740_991L }) }
    private fun values() = listOf(after, messageAfter, executionAfter, activityAfter, proposalAfter, artifactAfter)
    fun query(): Map<String, String> = listOf("after", "messageAfter", "executionAfter", "activityAfter", "proposalAfter", "artifactAfter").zip(values().map { it.toString() }).toMap() + ("limit" to "100")
    fun next(page: JsonObject) = AskCursors(page.number("nextEventId"), page.number("nextMessageSeq"), page.number("nextExecutionCursor"), page.number("nextActivityCursor"), page.number("nextProposalCursor"), page.number("nextArtifactCursor"))
}

data class AskScope(val identity: String, val agentId: String, val conversationId: String, val generation: Long)

/** No derived token/final or synthetic splitting. */
fun mergeMessages(existing: List<JsonObject>, incoming: List<JsonObject>, conversation: String): List<JsonObject> =
    (existing + incoming).filter { it.text("conversationId") == conversation }.associateBy { it.text("id") }.values.sortedBy { it.number("seq") }

fun statusShowsDots(phase: String) = phase in setOf("queued", "running", "tool_running", "cancelling")
fun contextIsBusy(phase: String) = statusShowsDots(phase) || phase == "waiting_approval"

fun quoteMessage(quote: String?, message: String): String {
    require(message.isNotBlank()) { "empty_message" }
    val combined = if (quote == null) message else quote.lines().joinToString("\n") { "> $it" } + "\n\n" + message
    require(combined.length <= 20_000) { "message_too_long" }
    return combined
}

/** Export only the explicit public projection; never serialize a response wholesale. */
fun exportMarkdown(messages: List<JsonObject>, artifacts: List<JsonObject> = emptyList(), audit: List<JsonObject> = emptyList()): String = buildString {
    append("# 聊天记录\n\n")
    messages.sortedBy { it.number("seq") }.forEach { row ->
        append("## "); append(if (row.text("role") == "user") "我" else if (row.text("role") == "assistant") "可及" else "系统")
        append("\n\n"); append(row.text("text")); append("\n\n")
    }
    if (audit.isNotEmpty()) {
        append("## 审批记录\n\n")
        audit.forEach { append(it.optionalText("summary").orEmpty()); append(" · "); append(it.text("status")); append("\n\n") }
    }
    if (artifacts.isNotEmpty()) {
        append("## 文件引用（不含文件内容）\n\n")
        artifacts.forEach { append("- "); append(it.text("name").replace("\n", " ")); append(" · "); append(it.number("bytes")); append(" bytes\n") }
    }
}
