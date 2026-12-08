package com.tangsong404.reachnews.state

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.domain.APIError
import com.tangsong404.reachnews.domain.DisplayTime
import com.tangsong404.reachnews.domain.ServiceTimeZone
import java.time.ZoneId

@Stable
class SettingsStore(
    private val client: APIClient
) {
    var timeZoneIdentifier by mutableStateOf(ServiceTimeZone.FALLBACK_IDENTIFIER)
        private set
    var timeZone by mutableStateOf<ZoneId>(ServiceTimeZone.resolve(null))
        private set
    var isLoaded by mutableStateOf(false)
        private set
    var lastError by mutableStateOf<APIError?>(null)
        private set

    val displayTimeZone: String get() = timeZoneIdentifier

    val isFallback: Boolean
        get() = timeZoneIdentifier == ServiceTimeZone.FALLBACK_IDENTIFIER && lastError != null

    suspend fun load() {
        try {
            val dto = client.settings()
            apply(dto.timeZone)
            lastError = null
        } catch (apiError: APIError) {
            applyFallback(apiError)
        } catch (e: Exception) {
            applyFallback(APIError.Transport(e.localizedMessage ?: e.message.orEmpty()))
        }
        isLoaded = true
    }

    fun apply(raw: String?) {
        val identifier = ServiceTimeZone.displayIdentifier(raw)
        val zone = ServiceTimeZone.resolve(raw)
        timeZoneIdentifier = identifier
        timeZone = zone
        DisplayTime.setZoneId(zone)
    }

    private fun applyFallback(error: APIError) {
        lastError = error
        apply(null)
    }
}
