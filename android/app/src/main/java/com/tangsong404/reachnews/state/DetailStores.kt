package com.tangsong404.reachnews.state

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.data.ChannelColorStoring
import com.tangsong404.reachnews.data.SavedBriefsStoring
import com.tangsong404.reachnews.design.ChannelTint
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.AskRole
import com.tangsong404.reachnews.domain.AskTurn
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.Entry
import com.tangsong404.reachnews.domain.Material
import com.tangsong404.reachnews.domain.Pagination
import java.time.Instant
import java.util.UUID

// MARK: - 日报详情

@Stable
class BriefDetailStore(
    val brief: Brief,
    private val client: APIClient
) {
    var materialsByID by mutableStateOf<Map<String, Material>>(emptyMap())
        private set
    var loadingMaterialIDs by mutableStateOf<Set<String>>(emptySet())
        private set
    var failedMaterialIDs by mutableStateOf<Set<String>>(emptySet())
        private set
    var error by mutableStateOf<APIError?>(null)
        private set
    var expandedEntryIDs by mutableStateOf<Set<String>>(emptySet())
        private set

    val channelID: String get() = brief.channelID

    fun isExpanded(entry: Entry): Boolean = expandedEntryIDs.contains(entry.id)

    suspend fun toggleExpanded(entry: Entry) {
        if (expandedEntryIDs.contains(entry.id)) {
            expandedEntryIDs = expandedEntryIDs - entry.id
        } else {
            expandedEntryIDs = expandedEntryIDs + entry.id
            loadMaterials(entry)
        }
    }

    fun material(id: String): Material? = materialsByID[id]
    fun isLoading(materialID: String): Boolean = loadingMaterialIDs.contains(materialID)
    fun didFail(materialID: String): Boolean = failedMaterialIDs.contains(materialID)

    suspend fun loadMaterials(entry: Entry) {
        val missing = entry.materialIDs.filter { materialsByID[it] == null && !loadingMaterialIDs.contains(it) }
        if (missing.isEmpty()) return

        for (materialID in missing) {
            loadingMaterialIDs = loadingMaterialIDs + materialID
            try {
                val material = client.material(briefID = brief.id, materialID = materialID)
                materialsByID = materialsByID + (materialID to material)
                failedMaterialIDs = failedMaterialIDs - materialID
            } catch (apiError: APIError) {
                failedMaterialIDs = failedMaterialIDs + materialID
                if (apiError == APIError.Unauthorized) {
                    error = apiError
                    return
                }
            } catch (_: Exception) {
                failedMaterialIDs = failedMaterialIDs + materialID
            } finally {
                loadingMaterialIDs = loadingMaterialIDs - materialID
            }
        }
    }
}

// MARK: - 追问

@Stable
class AskStore(
    private val briefID: String,
    private val client: APIClient
) {
    var turns by mutableStateOf<List<AskTurn>>(emptyList())
        private set
    var isLoadingHistory by mutableStateOf(false)
        private set
    var isLoadingMore by mutableStateOf(false)
        private set
    var isSending by mutableStateOf(false)
        private set
    var hasMore by mutableStateOf(false)
        private set
    var error by mutableStateOf<APIError?>(null)
        private set
    var sendFailureMessageKey by mutableStateOf<String?>(null)
        private set
    var lastCitedItemIDs by mutableStateOf<List<String>>(emptyList())
        private set
    var lastAnswerWasDeterministic by mutableStateOf(false)
        private set
    var citedMaterials by mutableStateOf<Map<String, Material>>(emptyMap())
        private set

    var draft by mutableStateOf("")

    private var nextCursor: String? = null

    val canSend: Boolean
        get() = draft.trim().isNotEmpty() && !isSending

    val isEmpty: Boolean
        get() = !isLoadingHistory && turns.isEmpty()

    suspend fun loadHistoryIfNeeded() {
        if (turns.isNotEmpty() || isLoadingHistory) return
        loadHistory()
    }

    suspend fun loadHistory() {
        isLoadingHistory = true
        error = null
        try {
            val page = client.askHistory(briefID = briefID, cursor = null, limit = Pagination.DEFAULT_LIMIT)
            turns = page.items.sortedBy { it.createdAt }
            nextCursor = page.nextCursor
            hasMore = page.nextCursor != null
        } catch (apiError: APIError) {
            error = apiError
        } catch (e: Exception) {
            error = APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        } finally {
            isLoadingHistory = false
        }
    }

    suspend fun loadMore() {
        val cursor = nextCursor
        if (!hasMore || isLoadingMore || cursor == null) return
        isLoadingMore = true
        try {
            val page = client.askHistory(briefID = briefID, cursor = cursor, limit = Pagination.DEFAULT_LIMIT)
            val seen = turns.map { it.id }.toMutableSet()
            val merged = turns.toMutableList()
            for (turn in page.items) {
                if (seen.add(turn.id)) merged.add(turn)
            }
            turns = merged.sortedBy { it.createdAt }
            nextCursor = page.nextCursor
            hasMore = page.nextCursor != null
        } catch (apiError: APIError) {
            error = apiError
        } catch (e: Exception) {
            error = APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        } finally {
            isLoadingMore = false
        }
    }

    suspend fun send() {
        val message = draft.trim()
        if (message.isEmpty() || isSending) return

        isSending = true
        sendFailureMessageKey = null

        val userTurn = AskTurn(
            id = "local-user-${UUID.randomUUID()}",
            role = AskRole.USER,
            message = message,
            createdAt = Instant.now()
        )
        turns = turns + userTurn

        try {
            val response = client.ask(briefID = briefID, message = message)
            turns = turns + response.turn
            lastCitedItemIDs = response.citedItemIDs
            lastAnswerWasDeterministic = response.isDeterministic
            draft = ""
            loadCitedMaterials()
        } catch (apiError: APIError) {
            draft = message
            sendFailureMessageKey = apiError.messageKey
            error = apiError
        } catch (e: Exception) {
            draft = message
            sendFailureMessageKey = APIError.Transport("").messageKey
            error = APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        } finally {
            isSending = false
        }
    }

    fun dismissSendFailure() {
        sendFailureMessageKey = null
    }

    fun materialTitle(forItemID: String): String =
        citedMaterials[forItemID]?.title ?: forItemID

    fun materialHost(forItemID: String): String? =
        citedMaterials[forItemID]?.host

    private suspend fun loadCitedMaterials() {
        val missing = lastCitedItemIDs.filter { citedMaterials[it] == null }
        for (itemID in missing) {
            try {
                val material = client.material(briefID = briefID, materialID = itemID)
                citedMaterials = citedMaterials + (itemID to material)
            } catch (_: Exception) {
                // 退化显示 itemId
            }
        }
    }
}

// MARK: - 收藏

@Stable
class SavedStore(
    private val storage: SavedBriefsStoring
) {
    var savedIDs by mutableStateOf(storage.savedBriefIDs)
        private set

    fun isSaved(briefID: String): Boolean = savedIDs.contains(briefID)

    fun toggle(briefID: String) {
        savedIDs = storage.toggle(briefID)
    }
}

// MARK: - 频道颜色（仅本机）

@Stable
class ChannelColorStore(
    private val storage: ChannelColorStoring
) {
    var assignments by mutableStateOf(storage.assignments)
        private set

    fun colorIndex(forChannelID: String): Int? = assignments[forChannelID]

    fun effectiveIndex(forChannelID: String): Int =
        assignments[forChannelID] ?: ChannelTint.fallbackIndex(forChannelID)

    fun displayIndex(forChannel: Channel): Int {
        ChannelTint.paletteIndex(forChannel.subscriptionColor)?.let { return it }
        return effectiveIndex(forChannel.id)
    }

    fun setColorIndex(index: Int, forChannelID: String) {
        storage.setColorIndex(index, forChannelID)
        assignments = storage.assignments
    }

    fun suggestedIndex(): Int =
        ChannelTint.leastUsedIndex(assignments.values.toList())

    fun forget(channelID: String) {
        storage.remove(channelID)
        assignments = storage.assignments
    }
}
