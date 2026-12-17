package com.tangsong404.reachnews.state

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.data.PreferencesStoring
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.BriefDayGroup
import com.tangsong404.reachnews.domain.BriefFeed
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.FeedFilter
import com.tangsong404.reachnews.domain.L10n
import com.tangsong404.reachnews.domain.Pagination
import com.tangsong404.reachnews.domain.PollingBaseline
import java.util.Locale

@Stable
class BriefFeedStore(
    private val client: APIClient,
    private val preferences: PreferencesStoring
) {
    var briefs by mutableStateOf<List<Brief>>(emptyList())
        private set
    var channelsByID by mutableStateOf<Map<String, Channel>>(emptyMap())
        private set
    var isLoadingFirstPage by mutableStateOf(false)
        private set
    var isLoadingMore by mutableStateOf(false)
        private set
    var hasMore by mutableStateOf(true)
        private set
    var error by mutableStateOf<APIError?>(null)
        private set
    var newBriefIDs by mutableStateOf<Set<String>>(emptySet())
        private set
    var isRefreshing by mutableStateOf(false)
        private set

    var searchText by mutableStateOf("")
    var filter by mutableStateOf(FeedFilter())

    private var nextCursor: String? = null

    val visibleBriefs: List<Brief>
        get() = BriefFeed.filtered(briefs, query = searchText, filter = filter)

    val groupedBriefs: List<BriefDayGroup>
        get() = BriefFeed.groupedByDay(visibleBriefs)

    val visibleCount: Int get() = visibleBriefs.size
    val totalChannelCount: Int get() = channelsByID.size

    val allChannels: List<Channel>
        get() = channelsByID.values.sortedBy { it.name.lowercase() }

    val isLoading: Boolean get() = isLoadingFirstPage || isRefreshing
    val isEmpty: Boolean get() = !isLoading && briefs.isEmpty() && error == null
    val hasNoResults: Boolean get() = !isLoading && briefs.isNotEmpty() && visibleBriefs.isEmpty()

    fun channel(forChannelID: String): Channel? = channelsByID[forChannelID]

    fun channelName(forChannelID: String, locale: Locale = Locale.getDefault()): String =
        channelsByID[forChannelID]?.name ?: L10n.string("channel.unknown", locale)

    fun displayName(forBrief: Brief, locale: Locale = Locale.getDefault()): String {
        val name = forBrief.channelName
        if (!name.isNullOrEmpty()) return name
        return channelName(forBrief.channelID, locale)
    }

    fun isNew(brief: Brief): Boolean = newBriefIDs.contains(brief.id)

    fun forgetChannel(channelID: String) {
        channelsByID = channelsByID - channelID
        briefs = briefs.filter { it.channelID != channelID }
        val validIDs = briefs.map { it.id }.toSet()
        newBriefIDs = newBriefIDs.intersect(validIDs)
        filter = filter.copy(channelIDs = filter.channelIDs - channelID)
    }

    suspend fun loadIfNeeded() {
        if (briefs.isNotEmpty() || isLoadingFirstPage) return
        loadFirstPage()
    }

    suspend fun loadFirstPage() {
        if (isLoadingFirstPage) return
        isLoadingFirstPage = true
        error = null
        try {
            loadAllChannels()
            resetPagination()
            val page = fetchNextPage()
            briefs = BriefFeed.merge(existing = emptyList(), incoming = page.items)
            hasMore = page.nextCursor != null
            advancePollingBaseline()
        } catch (apiError: APIError) {
            error = apiError
        } catch (e: Exception) {
            error = APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        } finally {
            isLoadingFirstPage = false
        }
    }

    suspend fun refresh() {
        if (isRefreshing) return
        isRefreshing = true
        error = null
        try {
            loadAllChannels()
            resetPagination()
            val page = fetchNextPage()
            briefs = BriefFeed.merge(existing = briefs, incoming = page.items)
            hasMore = page.nextCursor != null
            advancePollingBaseline()
        } catch (apiError: APIError) {
            if (apiError.isOffline) {
                briefs = emptyList()
                hasMore = false
            }
            error = apiError
        } catch (e: Exception) {
            error = APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        } finally {
            isRefreshing = false
        }
    }

    suspend fun loadMoreIfNeeded(appearing: Brief) {
        val last = briefs.lastOrNull() ?: return
        if (last.id == appearing.id) {
            loadMore()
        }
    }

    suspend fun loadMore() {
        if (!hasMore || isLoadingMore) return
        isLoadingMore = true
        try {
            val page = fetchNextPage()
            briefs = BriefFeed.merge(existing = briefs, incoming = page.items)
            hasMore = page.nextCursor != null
        } catch (apiError: APIError) {
            error = apiError
        } catch (e: Exception) {
            error = APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
        } finally {
            isLoadingMore = false
        }
    }

    suspend fun loadUntilCoveringFilter() {
        val bound = filter.requiredLowerBound ?: return
        var rounds = 0
        while (hasMore && !BriefFeed.coversLowerBound(briefs, bound) && rounds < 20) {
            val previousCount = briefs.size
            loadMore()
            rounds += 1
            if (briefs.size == previousCount) break
        }
    }

    suspend fun reloadChannels() {
        loadAllChannels()
    }

    suspend fun pollCursor() {
        advancePollingBaseline()
    }

    fun clearNewContentMarkers() {
        newBriefIDs = emptySet()
    }

    private fun resetPagination() {
        nextCursor = null
        hasMore = true
    }

    private suspend fun fetchNextPage() = run {
        if (channelsByID.isEmpty()) {
            loadAllChannels()
        }
        val page = client.allBriefs(cursor = nextCursor, limit = Pagination.DEFAULT_LIMIT)
        nextCursor = page.nextCursor
        page
    }

    private suspend fun loadAllChannels() {
        var cursor: String? = null
        val collected = mutableListOf<Channel>()
        var rounds = 0
        do {
            try {
                val page = client.channels(cursor = cursor, limit = Pagination.MAX_LIMIT)
                collected.addAll(page.items)
                cursor = page.nextCursor
            } catch (_: Exception) {
                break
            }
            rounds += 1
        } while (cursor != null && rounds < 20)

        if (collected.isNotEmpty()) {
            channelsByID = collected.associateBy { it.id }
        }
    }

    private suspend fun advancePollingBaseline() {
        val baseline = preferences.lastSeenAt
        try {
            val payload = client.cursor(since = baseline)
            val knownIDs = briefs.map { it.id }.toSet()
            val incomingNew = payload.briefs.filter { !knownIDs.contains(it.id) }.map { it.id }
            if (incomingNew.isNotEmpty()) {
                newBriefIDs = newBriefIDs + incomingNew
            }
            PollingBaseline.next(baseline, payload)?.let { advanced ->
                preferences.lastSeenAt = advanced
            }
            if (payload.channels.isNotEmpty()) {
                loadAllChannels()
            }
        } catch (_: Exception) {
            // 轮询失败不影响已加载内容
        }
    }
}
