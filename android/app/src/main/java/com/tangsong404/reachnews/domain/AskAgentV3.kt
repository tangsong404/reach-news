package com.tangsong404.reachnews.domain

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

// MARK: - Persistent Ask Agent v3 Models

@Serializable
data class AskAgent(
    val id: String,
    val userId: String,
    val activeConversationId: String,
    val userPrompt: String = "",
    val promptVersion: Int = 1,
    val contextGeneration: Int = 1,
    val createdAt: String = "",
    val updatedAt: String = "",
    val contextStatus: String = "available"
)

@Serializable
data class AskAgentCapabilities(
    val persistentAgent: Boolean = false,
    val contextSnapshots: Boolean = false,
    val messageSegments: Boolean = false,
    val approvalContinuation: Boolean = false,
    val askPromptEditable: Boolean = false,
    val personalPrompt: Boolean = false
) {
    val supported: Boolean
        get() = persistentAgent && contextSnapshots && messageSegments &&
            approvalContinuation && askPromptEditable && personalPrompt
}

@Serializable
data class AskAgentRunningActivity(
    val id: String,
    val toolName: String,
    val title: String,
    val status: String
)

@Serializable
data class AskAgentState(
    val agentId: String,
    val conversationId: String? = null,
    val epoch: String = "",
    val revision: Int = 0,
    val phase: String = "idle",
    val queueCount: Int = 0,
    val activeExecutionId: String? = null,
    val waitingRequestId: String? = null,
    val runningActivity: AskAgentRunningActivity? = null,
    val lastError: String? = null
) {
    val busy: Boolean
        get() = phase in setOf("queued", "running", "tool_running", "waiting_approval", "cancelling")
}

@Serializable
data class AskAgentStatusEvent(
    val id: Int,
    val type: String,
    val payload: AskAgentState,
    val createdAt: String = ""
)

@Serializable
data class AskAgentEventPage(
    val status: AskAgentState,
    val events: List<AskAgentStatusEvent> = emptyList(),
    val nextEventId: Int = 0,
    val hasMore: Boolean = false
)

@Serializable
data class AskConversation(
    val id: String,
    val userId: String,
    val briefId: String? = null,
    val kind: String? = null,
    val createdAt: String? = null,
    val updatedAt: String? = null
)

@Serializable
data class AskMessageAttachment(
    val name: String,
    val mime: String,
    val bytes: Int,
    val thumbnailURL: String? = null
)

@Serializable
data class AskMessage(
    val id: String,
    val conversationId: String,
    val executionId: String? = null,
    val seq: Int,
    val role: String,
    val text: String,
    val status: String,
    val createdAt: String,
    val kind: String? = null,
    val proposalId: String? = null,
    val decision: String? = null,
    val segmentSeq: Int? = null,
    val isFinal: Int? = null,
    val attachments: List<AskMessageAttachment>? = null
)

@Serializable
data class AskExecution(
    val id: String,
    val conversationId: String,
    val messageId: String,
    val requestId: String,
    val status: String,
    val cancelRequestedAt: String? = null,
    val error: String? = null,
    val createdAt: String = "",
    val updatedAt: String = "",
    val sourceBriefId: String? = null
) {
    val active: Boolean get() = status in setOf("running", "queued", "waiting_approval")
    val working: Boolean get() = status == "running" || status == "queued"
}

@Serializable
data class AskActivity(
    val id: String,
    val conversationId: String,
    val executionId: String,
    val toolName: String? = null,
    val title: String,
    val status: String,
    val createdAt: String = "",
    val finishedAt: String? = null
)

@Serializable
data class AskApprovalTarget(
    val kind: String? = null,
    val channelId: String? = null,
    val name: String? = null
)

@Serializable
data class AskApprovalWarning(
    val code: String? = null,
    val message: String? = null
)

@Serializable
data class AskProposal(
    val id: String,
    val conversationId: String,
    val executionId: String,
    val operation: String,
    val payload: JsonElement? = null,
    val status: String,
    val result: JsonElement? = null,
    val preview: JsonObject? = null,
    val expiresAt: String = "",
    val createdAt: String = "",
    val decidedAt: String? = null,
    val toolCallId: String? = null,
    val summary: String? = null,
    val target: AskApprovalTarget? = null,
    val effects: List<String>? = null,
    val warnings: List<AskApprovalWarning>? = null,
    val version: Int? = null,
    val decision: String? = null,
    val actionStatus: String? = null
) {
    val isPending: Boolean get() = status == "pending"
}

@Serializable
data class AskSnapshot(
    val protocolVersion: Int? = null,
    val conversation: AskConversation,
    val messages: List<AskMessage> = emptyList(),
    val executions: List<AskExecution> = emptyList(),
    val activities: List<AskActivity> = emptyList(),
    val proposals: List<AskProposal> = emptyList(),
    val nextEventId: Int = 0,
    val nextMessageSeq: Int = 0,
    val nextExecutionCursor: Int = 0,
    val nextActivityCursor: Int = 0,
    val nextProposalCursor: Int = 0,
    val nextArtifactCursor: Int = 0
)

@Serializable
data class AskAgentBootstrap(
    val protocolVersion: Int,
    val capabilities: AskAgentCapabilities,
    val agent: AskAgent,
    val state: AskAgentState,
    val context: AskSnapshot? = null
) {
    val supported: Boolean get() = protocolVersion == 3 && capabilities.supported
}

@Serializable
data class AskAgentMessageReceipt(
    val agent: AskAgent,
    val conversation: AskConversation,
    val execution: AskExecution,
    val message: AskMessage,
    val reused: Boolean = false,
    val state: AskAgentState
)

@Serializable
data class AskContextArchiveMetadata(
    val id: String,
    val name: String,
    val createdAt: String,
    val available: Boolean = true,
    val status: String = "available",
    val fileCount: Int = 0,
    val bytes: Int = 0,
    val readOnly: Boolean = true
)

@Serializable
data class AskContextArchiveList(
    val items: List<AskContextArchiveMetadata> = emptyList(),
    val hasMore: Boolean = false,
    val nextCursor: String? = null
)

@Serializable
data class AskSaveReceipt(
    val snapshot: AskContextArchiveMetadata,
    val conversation: AskConversation,
    val agent: AskAgent,
    val reused: Boolean = false,
    val state: AskAgentState
)

@Serializable
data class AskClearReceipt(
    val conversation: AskConversation,
    val agent: AskAgent,
    val reused: Boolean = false,
    val state: AskAgentState
)

@Serializable
data class AskRestoreReceipt(
    val snapshot: AskContextArchiveMetadata,
    val conversation: AskConversation,
    val safetySnapshotId: String? = null,
    val agent: AskAgent,
    val reused: Boolean = false,
    val state: AskAgentState
)

@Serializable
data class AskDecisionReceipt(
    val proposal: AskProposal,
    val execution: AskExecution? = null
)
