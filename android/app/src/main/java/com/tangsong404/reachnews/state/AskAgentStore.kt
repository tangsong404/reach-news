package com.tangsong404.reachnews.state

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.AskAgentAPIClient
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.AskActivity
import com.tangsong404.reachnews.domain.AskAgent
import com.tangsong404.reachnews.domain.AskAgentState
import com.tangsong404.reachnews.domain.AskContextArchiveMetadata
import com.tangsong404.reachnews.domain.AskExecution
import com.tangsong404.reachnews.domain.AskMessage
import com.tangsong404.reachnews.domain.AskProposal
import java.util.UUID

@Stable
class AskAgentStore(
    private val api: AskAgentAPIClient
) {
    var agent by mutableStateOf<AskAgent?>(null)
        private set
    var state by mutableStateOf<AskAgentState?>(null)
        private set
    var messages by mutableStateOf<List<AskMessage>>(emptyList())
        private set
    var executions by mutableStateOf<List<AskExecution>>(emptyList())
        private set
    var activities by mutableStateOf<List<AskActivity>>(emptyList())
        private set
    var proposals by mutableStateOf<List<AskProposal>>(emptyList())
        private set
    var archives by mutableStateOf<List<AskContextArchiveMetadata>>(emptyList())
        private set
    var archiveCursor by mutableStateOf<String?>(null)
        private set
    var hasMoreArchives by mutableStateOf(false)
        private set

    var loading by mutableStateOf(false)
        private set
    var sending by mutableStateOf(false)
        private set
    var operating by mutableStateOf(false)
        private set
    var available by mutableStateOf(false)
        private set
    var restricted by mutableStateOf(false)
        private set
    var errorKey by mutableStateOf<String?>(null)
        private set
    var agentEventID by mutableIntStateOf(0)
        private set

    var draft by mutableStateOf("")

    val busy: Boolean
        get() = (state?.busy == true) || executions.any { it.active }

    val canSend: Boolean
        get() = draft.trim().isNotEmpty() && !sending && available && !restricted

    val canManage: Boolean
        get() = available && agent != null && !busy && !operating && !loading && !sending

    val pendingProposals: List<AskProposal>
        get() = proposals.filter { it.isPending }

    val activeExecution: AskExecution?
        get() = executions.lastOrNull { it.active }

    suspend fun activate() {
        if (loading) return
        loading = true
        errorKey = null
        try {
            val bootstrap = api.bootstrap()
            if (!bootstrap.supported) {
                available = false
                errorKey = "agent.unavailable"
                return
            }
            agent = bootstrap.agent
            state = bootstrap.state
            available = true
            restricted = bootstrap.context == null ||
                bootstrap.agent.contextStatus == "restricted" ||
                bootstrap.state.phase == "restricted"
            if (bootstrap.context != null && !restricted) {
                applySnapshot(bootstrap.context)
                refreshConversation()
            } else {
                clearMessages()
            }
        } catch (e: APIError) {
            errorKey = e.messageKey
            if (e == APIError.NotFound) available = false
        } catch (_: Exception) {
            errorKey = "agent.unavailable"
        } finally {
            loading = false
        }
    }

    suspend fun refreshConversation() {
        val convID = agent?.activeConversationId ?: return
        if (restricted) return
        try {
            val snapshot = api.context(convID, after = 0)
            applySnapshot(snapshot)
            val latestState = api.state()
            state = latestState
        } catch (_: Exception) {
            // Keep existing messages on transient poll error
        }
    }

    suspend fun send(sourceBriefID: String? = null) {
        val text = draft.trim()
        if (text.isEmpty() || sending) return
        sending = true
        errorKey = null
        val requestID = UUID.randomUUID().toString()
        try {
            val receipt = api.enqueue(text = text, requestID = requestID, sourceBriefID = sourceBriefID)
            agent = receipt.agent
            state = receipt.state
            if (messages.none { it.id == receipt.message.id }) {
                messages = (messages + receipt.message).sortedBy { it.seq }
            }
            if (executions.none { it.id == receipt.execution.id }) {
                executions = executions + receipt.execution
            }
            draft = ""
            refreshConversation()
        } catch (e: APIError) {
            errorKey = e.messageKey
        } catch (_: Exception) {
            errorKey = "ask.private.requestFailed"
        } finally {
            sending = false
        }
    }

    suspend fun cancelActive() {
        val exec = activeExecution ?: return
        try {
            api.cancelExecution(exec.id, UUID.randomUUID().toString())
            refreshConversation()
        } catch (_: Exception) {
        }
    }

    suspend fun decideProposal(proposal: AskProposal, decision: String, answer: String? = null) {
        val version = proposal.version ?: 1
        try {
            val receipt = api.decideProposal(
                proposalID = proposal.id,
                decision = decision,
                expectedVersion = version,
                requestID = UUID.randomUUID().toString(),
                answer = answer
            )
            proposals = proposals.map { if (it.id == receipt.proposal.id) receipt.proposal else it }
            refreshConversation()
        } catch (e: APIError) {
            errorKey = e.messageKey
        } catch (_: Exception) {
            errorKey = "ask.private.requestFailed"
        }
    }

    suspend fun updatePrompt(prompt: String, expectedVersion: Int): Boolean {
        return try {
            val updated = api.updatePrompt(prompt, expectedVersion)
            agent = updated
            true
        } catch (e: APIError) {
            errorKey = e.messageKey
            false
        } catch (_: Exception) {
            errorKey = "ask.private.requestFailed"
            false
        }
    }

    suspend fun loadArchives(reset: Boolean = false) {
        if (!available) return
        try {
            val page = api.archives(after = if (reset) null else archiveCursor)
            archives = if (reset) page.items else (archives + page.items).distinctBy { it.id }
            archiveCursor = page.nextCursor
            hasMoreArchives = page.hasMore
        } catch (e: APIError) {
            errorKey = e.messageKey
        } catch (_: Exception) {
        }
    }

    suspend fun perform(action: String, name: String = "", snapshotID: String? = null): Boolean {
        val currentAgent = agent ?: return false
        if (!canManage) return false
        operating = true
        errorKey = null
        val reqID = UUID.randomUUID().toString()
        val convID = currentAgent.activeConversationId
        return try {
            when (action) {
                "save" -> {
                    val receipt = api.save(name, reqID, convID)
                    agent = receipt.agent
                    state = receipt.state
                    loadArchives(reset = true)
                }
                "archive" -> {
                    val receipt = api.archive(name, reqID, convID)
                    agent = receipt.agent
                    state = receipt.state
                    restricted = false
                    clearMessages()
                    refreshConversation()
                    loadArchives(reset = true)
                }
                "clear" -> {
                    val receipt = api.clear(reqID, convID)
                    agent = receipt.agent
                    state = receipt.state
                    restricted = false
                    clearMessages()
                    refreshConversation()
                }
                "restore" -> {
                    val sid = snapshotID ?: return false
                    val receipt = api.restore(sid, reqID, convID)
                    agent = receipt.agent
                    state = receipt.state
                    restricted = false
                    clearMessages()
                    refreshConversation()
                }
            }
            true
        } catch (e: APIError) {
            errorKey = e.messageKey
            false
        } catch (_: Exception) {
            errorKey = "ask.private.requestFailed"
            false
        } finally {
            operating = false
        }
    }

    private fun applySnapshot(snapshot: com.tangsong404.reachnews.domain.AskSnapshot) {
        messages = snapshot.messages.sortedBy { it.seq }
        executions = snapshot.executions
        activities = snapshot.activities
        proposals = snapshot.proposals
    }

    private fun clearMessages() {
        messages = emptyList()
        executions = emptyList()
        activities = emptyList()
        proposals = emptyList()
    }
}
