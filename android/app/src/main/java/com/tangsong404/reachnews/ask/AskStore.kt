package com.tangsong404.reachnews.ask

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.*
import java.util.UUID

interface AskJournal {
    fun read(): JsonObject?
    /** Must persist atomically before networking, or throw. */
    fun write(record: JsonObject?)
}

data class AskScreenState(
    val agent: JsonObject? = null, val status: JsonObject? = null,
    val messages: List<JsonObject> = emptyList(), val executions: List<JsonObject> = emptyList(),
    val proposals: List<JsonObject> = emptyList(), val artifacts: List<JsonObject> = emptyList(),
    val archives: List<JsonObject> = emptyList(), val loading: Boolean = false,
    val operating: Boolean = false, val error: String? = null, val pending: JsonObject? = null
) {
    val restricted get() = agent?.text("contextStatus") == "restricted"
    val phase get() = status?.text("phase") ?: "idle"
    val busy get() = contextIsBusy(phase) || executions.any { it.text("status") in setOf("queued", "running", "waiting_approval") }
}

/** One instance per authenticated identity. Replacing identity requires close(), then a new instance. */
class AskStore(private val identity: String, private val api: AskApi, private val journal: AskJournal) {
    private val mutable = MutableStateFlow(AskScreenState())
    val state = mutable.asStateFlow()
    private val writes = Mutex()
    private var alive = true
    private var refreshVersion = 0L
    private var agentCursor = 0L
    private fun live() { check(alive) { "retired_identity" } }
    fun scope(): AskScope? = mutable.value.agent?.let { AskScope(identity, it.text("id"), it.text("activeConversationId"), it.number("contextGeneration")) }
    private fun requireScope(expected: AskScope?) { live(); check(scope() == expected) { "context_changed" } }
    fun close() { alive = false; refreshVersion++; mutable.value = AskScreenState() }
    private fun update(transform: (AskScreenState) -> AskScreenState) { if (alive) mutable.value = transform(mutable.value) }
    private fun savePending(record: JsonObject?) {
        live(); journal.write(record); update { it.copy(pending = record) }
    }
    private fun failure(error: Throwable) {
        if (error is CancellationException) throw error
        val code = (error as? AskFailure)?.code ?: error.message ?: "request_failed"
        if (code in setOf("unauthorized", "source_access_revoked", "not_found")) {
            refreshVersion++
            update { it.copy(messages = emptyList(), proposals = emptyList(), executions = emptyList(), artifacts = emptyList(), error = code) }
        } else update { it.copy(error = code) }
    }
    suspend fun refresh() {
        live(); val ticket = ++refreshVersion
        update { it.copy(loading = true, error = null) }
        try {
            val bootstrap = api.bootstrap(); live()
            if (ticket != refreshVersion) return
            val profile = bootstrap.objectAt("agent")
            val old = scope()
            val incoming = AskScope(identity, profile.text("id"), profile.text("activeConversationId"), profile.number("contextGeneration"))
            if (old != incoming) {
                agentCursor = 0
                update { it.copy(messages = emptyList(), executions = emptyList(), proposals = emptyList(), artifacts = emptyList(), archives = emptyList(), status = null) }
            }
            val retainedProfile = mutable.value.agent?.takeIf { it.text("id") == profile.text("id") && it.number("promptVersion") > profile.number("promptVersion") }
            update { it.copy(agent = if (retainedProfile == null) profile else JsonObject(profile + mapOf("userPrompt" to retainedProfile.getValue("userPrompt"), "promptVersion" to retainedProfile.getValue("promptVersion")))) }
            applyStatus(bootstrap.objectAt("state"), incoming)
            val pending = journal.read()?.takeIf { it.text("identity") == identity }
            update { it.copy(pending = pending) }
            if (profile.text("contextStatus") == "restricted") {
                update { it.copy(messages = emptyList(), executions = emptyList(), proposals = emptyList(), artifacts = emptyList()) }
                return
            }
            // Start every mutable-entity collection at zero. Bootstrap's truncated first page is not a full history.
            var cursor = AskCursors()
            val pages = mutableListOf<JsonObject>()
            var done = false
            repeat(10_000) {
                if (!done) {
                    val page = api.context(incoming.conversationId, cursor)
                    requireScope(incoming); if (ticket != refreshVersion) return
                    check(page.objectAt("conversation").text("id") == incoming.conversationId) { "mixed_context" }
                    for (key in listOf("messages", "executions", "proposals", "artifacts", "events", "activities")) {
                        check(page.rows(key).all { it.text("conversationId") == incoming.conversationId }) { "mixed_context" }
                    }
                    pages += page
                    val more = page.objectAt("hasMore").values.any { it.jsonPrimitive.boolean }
                    val next = cursor.next(page)
                    check(!more || next != cursor) { "pagination_no_progress" }
                    cursor = next
                    done = !more
                }
            }
            check(done) { "pagination_limit" }
            requireScope(incoming); if (ticket != refreshVersion) return
            fun merged(key: String) = pages.flatMap { it.rows(key) }.associateBy { it.text("id") }.values.toList()
            val messages = mergeMessages(emptyList(), merged("messages"), incoming.conversationId)
            val current = mutable.value
            val executions = merged("executions").map { row ->
                current.executions.find { it.text("id") == row.text("id") && it.text("status") in setOf("completed", "failed", "cancelled") && row.text("status") in setOf("queued", "running", "waiting_approval") } ?: row
            }
            val proposals = merged("proposals").map { row -> current.proposals.find { it.text("id") == row.text("id") && it.number("version") > row.number("version") } ?: row }
            update { it.copy(messages = messages, executions = executions, proposals = proposals, artifacts = merged("artifacts")) }
            pages.forEach { applyStatus(it.objectAt("state"), incoming) }
            // Exact request-id/text/source reconciliation never activates a historical receipt context.
            pending?.takeIf { it.text("kind") == "message" }?.let { record ->
                if (executions.any { execution -> execution.text("requestId") == record.text("requestId") && execution.optionalText("sourceBriefId") == record.optionalText("sourceBriefId") && messages.any { it.text("id") == execution.text("messageId") && it.text("text") == record.text("message") } }) savePending(null)
            }
        } catch (e: Throwable) { if (ticket == refreshVersion) failure(e) }
        finally { if (ticket == refreshVersion) update { it.copy(loading = false) } }
    }
    fun applyStatus(status: JsonObject, expected: AskScope): Boolean {
        if (!alive || scope() != expected) return false
        if (status.text("agentId") != expected.agentId || status.text("epoch") != "${expected.agentId}:${expected.generation}") return false
        if (status.optionalText("conversationId") != null && status.optionalText("conversationId") != expected.conversationId) return false
        val previous = mutable.value.status
        if (previous != null && status.number("revision") < previous.number("revision")) return false
        update { it.copy(status = status) }; return true
    }
    suspend fun poll() {
        val expected = scope() ?: return
        try {
            var after = agentCursor
            repeat(100) {
                val page = api.events(after); requireScope(expected)
                if (!applyStatus(page.objectAt("status"), expected)) { refresh(); return }
                for (event in page.rows("events")) {
                    if (event.number("id") > agentCursor) {
                        if (!applyStatus(event.objectAt("payload"), expected) && event.objectAt("payload").text("epoch") != "${expected.agentId}:${expected.generation}") { refresh(); return }
                        agentCursor = event.number("id")
                    }
                }
                val next = page.number("nextEventId")
                check(next >= after && (!page.flag("hasMore") || next > after)) { "pagination_no_progress" }
                agentCursor = maxOf(agentCursor, next)
                if (!page.flag("hasMore")) { refresh(); return }
                after = next
            }
            throw AskFailure("pagination_limit")
        } catch (e: Throwable) { failure(e) }
    }
    suspend fun send(message: String, source: String?, quote: String? = null) = writes.withLock {
        val expected = scope() ?: return@withLock
        if (mutable.value.pending != null || mutable.value.operating || mutable.value.restricted) return@withLock
        val text = quoteMessage(quote, message)
        val record = buildJsonObject {
            put("identity", identity); put("kind", "message"); put("requestId", UUID.randomUUID().toString())
            put("conversationId", expected.conversationId); put("generation", expected.generation)
            put("message", text); put("sourceBriefId", source?.let(::JsonPrimitive) ?: JsonNull)
        }
        try { savePending(record); dispatchPending(expected, record) } catch (e: Throwable) { failure(e) }
    }
    suspend fun retryPending() = writes.withLock {
        refresh()
        val record = mutable.value.pending ?: return@withLock
        val expected = scope() ?: return@withLock
        if (record.text("conversationId") != expected.conversationId) { update { it.copy(error = "pending_previous_context") }; return@withLock }
        try { dispatchPending(expected, record) } catch (e: Throwable) { failure(e) }
    }
    private suspend fun dispatchPending(expected: AskScope, record: JsonObject) {
        requireScope(expected); update { it.copy(operating = true, error = null) }
        try {
            val receipt = when (record.text("kind")) {
                "message" -> api.enqueue(record.text("message"), record.text("requestId"), record.optionalText("sourceBriefId"))
                "context" -> api.contextOperation(record.text("operation"), record.text("requestId"), record.text("conversationId"), record.optionalText("name").orEmpty(), record.optionalText("snapshotId"))
                "decision" -> api.decide(record.text("conversationId"), record.text("proposalId"), record.text("decision"), record.number("version"), record.text("requestId"))
                else -> throw AskFailure("invalid_pending")
            }
            live()
            if (record.text("kind") == "message") {
                check(receipt.objectAt("execution").text("requestId") == record.text("requestId") && receipt.objectAt("message").text("text") == record.text("message")) { "receipt_mismatch" }
            }
            // Response accepted: refresh authoritative active pointer, never apply a reused historical receipt as state.
            savePending(null); refresh()
        } catch (e: Throwable) {
            if (e is AskFailure && e.code in setOf("context_changed", "proposal_version_conflict", "legacy_context_read_only", "context_busy", "invalid_input")) {
                savePending(null); refresh()
            }
            throw e
        } finally { update { it.copy(operating = false) } }
    }
    suspend fun contextOperation(operation: String, confirmedScope: AskScope, name: String = "", snapshotId: String? = null) = writes.withLock {
        requireScope(confirmedScope)
        check(!mutable.value.busy && !mutable.value.loading && mutable.value.pending == null) { "context_busy" }
        check(!mutable.value.restricted || operation == "clear") { "source_access_revoked" }
        val record = buildJsonObject {
            put("identity", identity); put("kind", "context"); put("operation", operation); put("requestId", UUID.randomUUID().toString())
            put("conversationId", confirmedScope.conversationId); put("name", name); put("snapshotId", snapshotId?.let(::JsonPrimitive) ?: JsonNull)
        }
        try { savePending(record); dispatchPending(confirmedScope, record) } catch (e: Throwable) { failure(e) }
    }
    suspend fun updatePrompt(prompt: String, version: Long) = writes.withLock {
        val expected = scope() ?: return@withLock
        try {
            val profile = api.updatePrompt(prompt, version); requireScope(expected)
            update { it.copy(agent = profile, error = null) }
        } catch (e: Throwable) {
            if (e is AskFailure && e.code == "prompt_version_conflict") {
                val fresh = api.profile(); requireScope(expected); update { it.copy(agent = fresh) }
            }
            failure(e)
        }
    }
    suspend fun loadArchives() {
        val expected = scope() ?: return
        try {
            var after: String? = null; val items = linkedMapOf<String, JsonObject>(); var done = false
            repeat(10_000) {
                if (!done) {
                    val page = api.archives(after); requireScope(expected)
                    page.rows("items").forEach { items[it.text("id")] = it }
                    val next = page.optionalText("nextCursor"); done = !page.flag("hasMore")
                    check(done || next != null && next != after) { "pagination_no_progress" }; after = next
                }
            }
            check(done) { "pagination_limit" }; update { it.copy(archives = items.values.toList()) }
        } catch (e: Throwable) { failure(e) }
    }
    suspend fun archiveDetail(id: String): JsonObject {
        val expected = scope(); val detail = api.archiveDetail(id); requireScope(expected)
        check(detail.flag("available") && detail.text("status") == "available") { "source_access_revoked" }
        return detail
    }
    suspend fun decide(displayed: JsonObject, choice: String, confirmedScope: AskScope) = writes.withLock {
        requireScope(confirmedScope)
        check(choice in setOf("approve", "reject") && mutable.value.pending == null && !mutable.value.restricted)
        val proposal = mutable.value.proposals.firstOrNull { it.text("id") == displayed.text("id") }
        check(proposal == displayed && proposal.text("status") == "pending" && proposal.optionalText("decision") == null && proposal.text("actionStatus") == "not_started") { "proposal_changed" }
        check(proposal.optionalText("toolCallId") != null && !proposal.optionalText("summary").isNullOrBlank() && java.time.Instant.parse(proposal.text("expiresAt")).isAfter(java.time.Instant.now())) { "proposal_expired" }
        val execution = mutable.value.executions.first { it.text("id") == proposal.text("executionId") }
        check(execution.text("status") == "waiting_approval" && execution.optionalText("waitingRequestId") == proposal.text("id") && execution.optionalText("cancelRequestedAt") == null) { "proposal_not_waiting" }
        val record = buildJsonObject {
            put("identity", identity); put("kind", "decision"); put("requestId", UUID.randomUUID().toString())
            put("conversationId", confirmedScope.conversationId); put("proposalId", proposal.text("id")); put("executionId", execution.text("id")); put("decision", choice); put("version", proposal.number("version"))
        }
        try { savePending(record); dispatchPending(confirmedScope, record) } catch (e: Throwable) { failure(e) }
    }
    suspend fun exportCurrent(): String {
        val expected = scope(); refresh(); requireScope(expected)
        check(!mutable.value.loading && mutable.value.error == null && !mutable.value.restricted && mutable.value.pending == null) { "export_incomplete" }
        return exportMarkdown(mutable.value.messages, mutable.value.artifacts, mutable.value.proposals)
    }
}
