package com.tangsong404.reachnews.state

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.design.ChannelTint
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.ChannelChanges
import com.tangsong404.reachnews.domain.ChannelDraft
import com.tangsong404.reachnews.domain.CollectorSkill
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.Pagination
import com.tangsong404.reachnews.domain.Run
import com.tangsong404.reachnews.domain.Schedule
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope

@Stable
class ChannelStore(
    private val client: APIClient
) {
    var myChannels by mutableStateOf<List<Channel>>(emptyList())
        private set
    var subscribedChannels by mutableStateOf<List<Channel>>(emptyList())
        private set
    var discoverableChannels by mutableStateOf<List<Channel>>(emptyList())
        private set

    var latestRuns by mutableStateOf<Map<String, Run>>(emptyMap())
        private set
    var isLoading by mutableStateOf(false)
        private set
    var error by mutableStateOf<APIError?>(null)
        private set
    var discoverError by mutableStateOf<APIError?>(null)
        private set
    var isDiscovering by mutableStateOf(false)
        private set
    var isDiscoverExpanded by mutableStateOf(false)

    var pendingChannelIDs by mutableStateOf<Set<String>>(emptySet())
        private set
    var visibleChannelIDs by mutableStateOf<Set<String>>(emptySet())
        private set

    var connectors by mutableStateOf<List<Connector>>(emptyList())
        private set
    var collectorSkills by mutableStateOf<List<CollectorSkill>>(emptyList())
        private set
    var isCreating by mutableStateOf(false)
        private set
    var createError by mutableStateOf<APIError?>(null)
        private set

    val channels: List<Channel> get() = myChannels + subscribedChannels
    val isEmpty: Boolean get() = !isLoading && myChannels.isEmpty() && subscribedChannels.isEmpty() && error == null
    val isFullyEmpty: Boolean get() = isEmpty && discoverableChannels.isEmpty()

    fun channel(id: String): Channel? =
        myChannels.firstOrNull { it.id == id }
            ?: subscribedChannels.firstOrNull { it.id == id }
            ?: discoverableChannels.firstOrNull { it.id == id }

    fun latestRun(forChannelID: String): Run? = latestRuns[forChannelID]

    suspend fun load() = coroutineScope {
        if (isLoading) return@coroutineScope
        isLoading = true
        error = null
        discoverError = null
        try {
            val defaultDeferred = async { runCatching { fetchAll(discover = false) } }
            val discoverDeferred = async { runCatching { fetchAll(discover = true) } }

            discoverDeferred.await().fold(
                onSuccess = { list -> discoverableChannels = list.filter { it.canSubscribe } },
                onFailure = { e -> discoverError = normalized(e) }
            )

            defaultDeferred.await().fold(
                onSuccess = { list ->
                    apply(list)
                    refreshVisibleRuns()
                },
                onFailure = { e -> error = normalized(e) }
            )
        } finally {
            isLoading = false
        }
    }

    suspend fun loadDiscoverable() {
        if (isDiscovering) return
        isDiscovering = true
        discoverError = null
        try {
            val list = fetchAll(discover = true)
            discoverableChannels = list.filter { it.canSubscribe }
        } catch (e: Exception) {
            discoverError = normalized(e)
        } finally {
            isDiscovering = false
        }
    }

    private suspend fun fetchAll(discover: Boolean): List<Channel> {
        var cursor: String? = null
        val collected = mutableListOf<Channel>()
        var rounds = 0
        do {
            val page = client.channels(cursor = cursor, limit = Pagination.MAX_LIMIT, discover = discover)
            collected.addAll(page.items)
            cursor = page.nextCursor
            rounds += 1
        } while (cursor != null && rounds < 20)
        return collected
    }

    private fun apply(channels: List<Channel>) {
        myChannels = channels.filter { it.owner.isCreator }
        subscribedChannels = channels.filter { it.isSubscription }
    }

    private fun normalized(e: Throwable): APIError =
        (e as? APIError) ?: APIError.Transport(e.localizedMessage ?: e.message.orEmpty())

    suspend fun setEnabled(enabled: Boolean, forChannelID: String) {
        val index = myChannels.indexOfFirst { it.id == forChannelID }
        if (index < 0 || !myChannels[index].canEdit) return
        val original = myChannels[index].enabled

        myChannels = myChannels.toMutableList().also { it[index] = it[index].copy(enabled = enabled) }
        pendingChannelIDs = pendingChannelIDs + forChannelID
        error = null

        try {
            val updated = client.patchChannel(id = forChannelID, changes = ChannelChanges(enabled = enabled))
            replace(updated)
        } catch (e: Exception) {
            myChannels = myChannels.map {
                if (it.id == forChannelID) it.copy(enabled = original) else it
            }
            error = normalized(e)
        } finally {
            pendingChannelIDs = pendingChannelIDs - forChannelID
        }
    }

    suspend fun loadCreationOptions() {
        createError = null
        try {
            collectorSkills = client.collectorSkills()
        } catch (e: Exception) {
            createError = normalized(e)
        }
    }

    suspend fun create(
        name: String,
        prompt: String,
        tone: String,
        schedule: Schedule,
        collectorSkillIDs: List<String>,
        enabled: Boolean = true
    ): Channel? {
        if (isCreating) return null
        isCreating = true
        createError = null
        return try {
            val created = client.createChannel(name, prompt, tone, schedule, collectorSkillIDs, enabled)
            replace(created)
            created
        } catch (e: Exception) {
            createError = normalized(e)
            null
        } finally {
            isCreating = false
        }
    }

    suspend fun subscribe(channelID: String, colorIndex: Int): Channel? {
        if (pendingChannelIDs.contains(channelID)) return null
        pendingChannelIDs = pendingChannelIDs + channelID
        discoverError = null
        return try {
            client.subscribe(channelID, color = ChannelTint.paletteColorValue(colorIndex))
            val subscribed = client.channel(channelID)
            replace(subscribed)
            discoverableChannels = discoverableChannels.filter { it.id != channelID }
            subscribed
        } catch (e: Exception) {
            discoverError = normalized(e)
            null
        } finally {
            pendingChannelIDs = pendingChannelIDs - channelID
        }
    }

    suspend fun updateSubscriptionColor(channelID: String, colorIndex: Int): Channel? {
        if (pendingChannelIDs.contains(channelID)) return null
        pendingChannelIDs = pendingChannelIDs + channelID
        return try {
            val updated = client.updateSubscriptionColor(channelID, color = ChannelTint.paletteColorValue(colorIndex))
            replace(updated)
            updated
        } catch (e: Exception) {
            error = normalized(e)
            null
        } finally {
            pendingChannelIDs = pendingChannelIDs - channelID
        }
    }

    suspend fun unsubscribe(channelID: String): Boolean {
        if (pendingChannelIDs.contains(channelID)) return false
        pendingChannelIDs = pendingChannelIDs + channelID
        return try {
            client.unsubscribe(channelID)
            subscribedChannels = subscribedChannels.filter { it.id != channelID }
            latestRuns = latestRuns - channelID
            loadDiscoverable()
            true
        } catch (e: APIError) {
            if (e == APIError.NotFound) {
                subscribedChannels = subscribedChannels.filter { it.id != channelID }
                true
            } else {
                error = e
                false
            }
        } catch (e: Exception) {
            error = normalized(e)
            false
        } finally {
            pendingChannelIDs = pendingChannelIDs - channelID
        }
    }

    suspend fun fork(channelID: String): Channel? {
        if (isCreating) return null
        isCreating = true
        return try {
            val created = client.forkChannel(id = channelID)
            subscribedChannels = subscribedChannels.filter { it.id != channelID }
            latestRuns = latestRuns - channelID
            myChannels = listOf(created) + myChannels
            discoverableChannels = discoverableChannels.filter { it.id != channelID }
            created
        } catch (e: Exception) {
            error = normalized(e)
            null
        } finally {
            isCreating = false
        }
    }

    suspend fun delete(channelID: String): Boolean {
        createError = null
        return try {
            client.deleteChannel(id = channelID)
            removeLocally(channelID)
            true
        } catch (e: APIError) {
            if (e == APIError.NotFound) {
                removeLocally(channelID)
                true
            } else {
                createError = e
                false
            }
        } catch (e: Exception) {
            createError = normalized(e)
            false
        }
    }

    fun replace(channel: Channel) {
        val myIdx = myChannels.indexOfFirst { it.id == channel.id }
        if (myIdx >= 0) {
            if (!channel.owner.isCreator) {
                myChannels = myChannels.filterIndexed { i, _ -> i != myIdx }
                if (channel.isSubscription) {
                    subscribedChannels = listOf(channel) + subscribedChannels
                }
            } else {
                myChannels = myChannels.toMutableList().also { it[myIdx] = channel }
            }
            return
        }

        val subIdx = subscribedChannels.indexOfFirst { it.id == channel.id }
        if (subIdx >= 0) {
            if (channel.owner.isCreator) {
                subscribedChannels = subscribedChannels.filterIndexed { i, _ -> i != subIdx }
                myChannels = listOf(channel) + myChannels
            } else if (channel.isSubscription) {
                subscribedChannels = subscribedChannels.toMutableList().also { it[subIdx] = channel }
            } else {
                subscribedChannels = subscribedChannels.filterIndexed { i, _ -> i != subIdx }
            }
            return
        }

        val discIdx = discoverableChannels.indexOfFirst { it.id == channel.id }
        if (discIdx >= 0) {
            discoverableChannels = if (channel.canSubscribe) {
                discoverableChannels.toMutableList().also { it[discIdx] = channel }
            } else {
                discoverableChannels.filterIndexed { i, _ -> i != discIdx }
            }
            if (channel.isSubscription) {
                subscribedChannels = listOf(channel) + subscribedChannels
            }
            return
        }

        if (channel.owner.isCreator) {
            myChannels = listOf(channel) + myChannels
        } else if (channel.isSubscription) {
            subscribedChannels = listOf(channel) + subscribedChannels
        }
    }

    private fun removeLocally(channelID: String) {
        myChannels = myChannels.filter { it.id != channelID }
        subscribedChannels = subscribedChannels.filter { it.id != channelID }
        discoverableChannels = discoverableChannels.filter { it.id != channelID }
        latestRuns = latestRuns - channelID
    }

    fun updateVisibleChannels(ids: Set<String>) {
        visibleChannelIDs = ids
    }

    suspend fun refreshVisibleRuns() {
        val ids = visibleChannelIDs.toList()
        for (channelID in ids) {
            try {
                val page = client.runs(channelID = channelID, cursor = null, limit = 1)
                val run = page.items.firstOrNull()
                latestRuns = if (run != null) {
                    latestRuns + (channelID to run)
                } else {
                    latestRuns - channelID
                }
            } catch (_: Exception) {
                // 保留上一次结果
            }
        }
    }
}

@Stable
class ChannelEditor(
    val original: Channel,
    private val client: APIClient
) {
    var draft by mutableStateOf(ChannelDraft(original))
    var isSaving by mutableStateOf(false)
        private set
    var saveError by mutableStateOf<APIError?>(null)
        private set
    var didSave by mutableStateOf(false)
        private set

    var initialColorIndex by mutableStateOf<Int?>(null)
    var currentColorIndex by mutableStateOf<Int?>(null)

    val changes: ChannelChanges
        get() = draft.changes(against = original)

    val hasColorChange: Boolean
        get() {
            val init = initialColorIndex ?: return false
            val curr = currentColorIndex ?: return false
            return init != curr
        }

    val hasChanges: Boolean
        get() = !changes.isEmpty || hasColorChange

    val isBlockedByRunning: Boolean
        get() = saveError is APIError.Busy

    suspend fun save(): Channel? {
        if (!hasChanges || isSaving) return null
        isSaving = true
        saveError = null
        didSave = false
        try {
            val currentChanges = changes
            if (currentChanges.isEmpty) {
                initialColorIndex = currentColorIndex
                didSave = true
                return original
            }
            val updated = client.patchChannel(id = original.id, changes = currentChanges)
            initialColorIndex = currentColorIndex
            didSave = true
            return updated
        } catch (apiError: APIError) {
            saveError = apiError
            return null
        } catch (e: Exception) {
            saveError = APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
            return null
        } finally {
            isSaving = false
        }
    }
}
