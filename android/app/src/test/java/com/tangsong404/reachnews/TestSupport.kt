package com.tangsong404.reachnews

import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.data.ChannelColorStoring
import com.tangsong404.reachnews.data.CredentialProviding
import com.tangsong404.reachnews.data.HttpRequestData
import com.tangsong404.reachnews.data.HttpResponseData
import com.tangsong404.reachnews.data.HttpTransporting
import com.tangsong404.reachnews.data.PreferencesStoring
import com.tangsong404.reachnews.data.SavedBriefsStoring
import java.time.Instant

object Fixture {
    fun text(name: String): String {
        val stream = Fixture::class.java.classLoader?.getResourceAsStream("fixtures/$name.json")
            ?: error("Missing fixture: $name.json")
        return stream.bufferedReader(Charsets.UTF_8).use { it.readText() }
    }
}

class StubTransport(
    private val handler: (HttpRequestData) -> HttpResponseData
) : HttpTransporting {
    val recorded = mutableListOf<HttpRequestData>()

    constructor(json: String, status: Int = 200) : this({
        HttpResponseData(statusCode = status, body = json)
    })

    override suspend fun send(request: HttpRequestData): HttpResponseData {
        recorded.add(request)
        return handler(request)
    }
}

class InMemoryCredentials(
    private var storedToken: String? = "tok_test",
    private var storedExpiresAt: Instant? = Instant.now().plusSeconds(3600)
) : CredentialProviding {
    override fun token(): String? = storedToken
    override fun store(token: String) { storedToken = token }
    override fun clearToken() { storedToken = null; storedExpiresAt = null }
    override fun expiresAt(): Instant? = storedExpiresAt
    override fun store(expiresAt: Instant) { storedExpiresAt = expiresAt }
}

class InMemoryPreferences : PreferencesStoring {
    override var baseURLString: String = "https://reachapi.niuma.art"
    override var languagePreference: String = "system"
    override var lastSeenAt: Instant? = null
}

class InMemoryChannelColors : ChannelColorStoring {
    private val map = mutableMapOf<String, Int>()
    override val assignments: Map<String, Int> get() = map.toMap()
    override fun setColorIndex(index: Int, forChannelID: String) { map[forChannelID] = index }
    override fun colorIndex(forChannelID: String): Int? = map[forChannelID]
    override fun remove(channelID: String) { map.remove(channelID) }
}

class InMemorySavedBriefs : SavedBriefsStoring {
    private val ids = mutableSetOf<String>()
    override val savedBriefIDs: Set<String> get() = ids.toSet()
    override fun toggle(briefID: String): Set<String> {
        if (!ids.add(briefID)) ids.remove(briefID)
        return ids.toSet()
    }
}

object TestClient {
    fun make(
        transport: HttpTransporting,
        credentials: CredentialProviding = InMemoryCredentials()
    ): APIClient = APIClient(
        baseURL = "https://reachapi.niuma.art",
        transport = transport,
        credentials = credentials
    )
}
