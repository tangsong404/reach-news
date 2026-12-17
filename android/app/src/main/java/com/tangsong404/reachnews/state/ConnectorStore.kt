package com.tangsong404.reachnews.state

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.APIErrorCode
import com.tangsong404.reachnews.domain.Connector
import com.tangsong404.reachnews.domain.ConnectorCredentials
import com.tangsong404.reachnews.domain.ConnectorKey
import com.tangsong404.reachnews.domain.Pagination

@Stable
class ConnectorStore(
    private val clientProvider: () -> APIClient
) {
    constructor(client: APIClient) : this({ client })

    var connectors by mutableStateOf<List<Connector>>(emptyList())
        private set
    var isLoading by mutableStateOf(false)
        private set
    var error by mutableStateOf<APIError?>(null)
        private set
    var hasLoaded by mutableStateOf(false)
        private set

    var detail by mutableStateOf<ConnectorCredentials?>(null)
        private set
    var isLoadingDetail by mutableStateOf(false)
        private set
    var detailError by mutableStateOf<APIError?>(null)
        private set

    var isSaving by mutableStateOf(false)
        private set
    var saveError by mutableStateOf<APIError?>(null)
        private set
    var isUnbinding by mutableStateOf(false)
        private set
    var unbindError by mutableStateOf<APIError?>(null)
        private set

    private var cacheBaseURL: String? = null
    private var generation = 0
    private var detailGeneration = 0

    fun connector(id: String): Connector? = connectors.firstOrNull { it.id == id }

    /// 频道当前选择的连接器中，有 keys 且未全部连接的那些。
    fun unconfiguredConnectors(ids: Iterable<String>): List<Connector> =
        ids.distinct().mapNotNull { connector(it) }.filter { it.requiresConnection }

    /// 登出、切换账号、重新登录或更换 base URL 时丢弃全部连接状态缓存。
    fun reset() {
        clear()
    }

    fun clear() {
        generation += 1
        detailGeneration += 1
        cacheBaseURL = null
        connectors = emptyList()
        isLoading = false
        error = null
        hasLoaded = false
        detail = null
        isLoadingDetail = false
        detailError = null
        isSaving = false
        saveError = null
        isUnbinding = false
        unbindError = null
    }

    fun clearSaveError() {
        saveError = null
    }

    fun clearUnbindError() {
        unbindError = null
    }

    fun clearDetailError() {
        detailError = null
    }

    suspend fun load() {
        if (isLoading) return
        val api = client()
        val requestGeneration = generation
        isLoading = true
        error = null
        try {
            var cursor: String? = null
            val seenCursors = mutableSetOf<String>()
            val collected = mutableListOf<Connector>()
            var rounds = 0
            do {
                val page = api.connectors(cursor = cursor, limit = Pagination.MAX_LIMIT)
                collected.addAll(page.items)
                cursor = page.nextCursor
                rounds += 1
            } while (cursor != null && seenCursors.add(cursor) && rounds < 50)
            if (requestGeneration != generation) return
            connectors = collected.distinctBy { it.id }
            hasLoaded = true
        } catch (e: Exception) {
            if (requestGeneration != generation) return
            error = normalized(e)
        } finally {
            if (requestGeneration == generation) isLoading = false
        }
    }

    suspend fun loadDetail(id: String) {
        val api = client()
        val requestGeneration = generation
        val requestDetailGeneration = ++detailGeneration
        isLoadingDetail = true
        detailError = null
        if (detail?.id != id) detail = null
        try {
            val fetched = api.connectorCredentials(id)
            if (requestGeneration != generation || requestDetailGeneration != detailGeneration) return
            detail = fetched
            mergeDirectoryKeys(id, fetched.keys)
        } catch (e: Exception) {
            if (requestGeneration != generation || requestDetailGeneration != detailGeneration) return
            val normalized = normalized(e)
            detailError = normalized
            if (isNotFound(normalized)) {
                removeConnectorLocally(id)
                if (detail?.id == id) detail = null
            } else if (shouldRefresh(normalized)) {
                load()
            }
        } finally {
            if (requestGeneration == generation && requestDetailGeneration == detailGeneration) {
                isLoadingDetail = false
            }
        }
    }

    suspend fun saveCredential(connectorID: String, key: String, value: String): Boolean {
        if (isSaving) return false
        val api = client()
        val requestGeneration = generation
        isSaving = true
        saveError = null
        return try {
            val result = api.saveConnectorCredential(id = connectorID, key = key, value = value)
            if (requestGeneration != generation) return false
            applyKey(connectorID = connectorID, key = key, configured = result.configured)
            if (requestGeneration != generation) return false
            load()
            if (requestGeneration != generation) return false
            if (detail?.id == connectorID) {
                loadDetail(connectorID)
                if (requestGeneration != generation) return false
            }
            true
        } catch (e: Exception) {
            if (requestGeneration != generation) return false
            val normalized = normalized(e)
            if (requestGeneration != generation) return false
            saveError = normalized
            handleMutationError(normalized, connectorID, requestGeneration)
            false
        } finally {
            if (requestGeneration == generation) isSaving = false
        }
    }

    suspend fun unbindCredential(connectorID: String, key: String): Boolean {
        if (isUnbinding) return false
        val api = client()
        val requestGeneration = generation
        isUnbinding = true
        unbindError = null
        return try {
            val result = api.deleteConnectorCredential(id = connectorID, key = key)
            if (requestGeneration != generation) return false
            applyKey(connectorID = connectorID, key = key, configured = result.configured)
            if (requestGeneration != generation) return false
            load()
            if (requestGeneration != generation) return false
            if (detail?.id == connectorID) {
                loadDetail(connectorID)
                if (requestGeneration != generation) return false
            }
            true
        } catch (e: Exception) {
            if (requestGeneration != generation) return false
            val normalized = normalized(e)
            if (requestGeneration != generation) return false
            unbindError = normalized
            handleMutationError(normalized, connectorID, requestGeneration)
            false
        } finally {
            if (requestGeneration == generation) isUnbinding = false
        }
    }

    private fun client(): APIClient {
        val current = clientProvider()
        if (cacheBaseURL != null && cacheBaseURL != current.baseURL) {
            clear()
        }
        cacheBaseURL = current.baseURL
        return current
    }

    private fun applyKey(connectorID: String, key: String, configured: Boolean) {
        val index = connectors.indexOfFirst { it.id == connectorID }
        if (index >= 0) {
            val updated = connectors[index]
            val keys = updated.keys.map { if (it.key == key) it.copy(configured = configured) else it }
            connectors = connectors.toMutableList().also { it[index] = updated.copy(keys = keys) }
        }
        val currentDetail = detail
        if (currentDetail != null && currentDetail.id == connectorID) {
            detail = currentDetail.copy(
                keys = currentDetail.keys.map {
                    if (it.key == key) it.copy(configured = configured) else it
                }
            )
        }
    }

    private fun mergeDirectoryKeys(connectorID: String, keys: List<ConnectorKey>) {
        val index = connectors.indexOfFirst { it.id == connectorID }
        if (index >= 0) {
            val updated = connectors[index]
            connectors = connectors.toMutableList().also { it[index] = updated.copy(keys = keys) }
        }
    }

    private fun removeConnectorLocally(connectorID: String) {
        connectors = connectors.filter { it.id != connectorID }
    }

    private suspend fun handleMutationError(
        error: APIError,
        connectorID: String,
        requestGeneration: Int
    ) {
        if (requestGeneration != generation) return
        if (error == APIError.Unauthorized) return
        if (error is APIError.InvalidCredential) return
        if (isNotFound(error)) {
            detailError = error
            removeConnectorLocally(connectorID)
            if (detail?.id == connectorID) detail = null
            return
        }
        if (!shouldRefresh(error)) return
        val blocksEntry = error.isEntryBlockingConnectorError()
        if (blocksEntry) detailError = error
        if (requestGeneration != generation) return
        load()
        if (requestGeneration != generation) return
        if (!blocksEntry && detail?.id == connectorID) loadDetail(connectorID)
    }

    private fun APIError.isEntryBlockingConnectorError(): Boolean {
        val code = errorCode ?: return false
        return code == APIErrorCode.SkillDisabled ||
            code == APIErrorCode.SkillDeleted ||
            code == APIErrorCode.CollectorRoleRequired ||
            code == APIErrorCode.ShellEntrypointRequired ||
            code == APIErrorCode.CollectorUnavailable ||
            code == APIErrorCode.SkillApprovalRequired
    }

    private fun shouldRefresh(error: APIError): Boolean {
        val code = error.errorCode ?: return false
        return when (code) {
            APIErrorCode.CredentialNotPermitted,
            APIErrorCode.InvalidCredentialKey,
            APIErrorCode.SkillDisabled,
            APIErrorCode.SkillDeleted,
            APIErrorCode.CollectorRoleRequired,
            APIErrorCode.ShellEntrypointRequired,
            APIErrorCode.CollectorUnavailable,
            APIErrorCode.SkillApprovalRequired -> true
            else -> false
        }
    }

    private fun isNotFound(error: APIError): Boolean =
        error == APIError.NotFound || error is APIError.SkillNotFound

    private fun normalized(e: Throwable): APIError =
        (e as? APIError) ?: APIError.Transport(e.localizedMessage ?: e.message.orEmpty())
}
