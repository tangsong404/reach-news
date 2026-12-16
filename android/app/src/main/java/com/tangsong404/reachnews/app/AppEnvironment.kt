package com.tangsong404.reachnews.app

import android.content.Context
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.tangsong404.reachnews.data.APIClient
import com.tangsong404.reachnews.data.AskAgentAPIClient
import com.tangsong404.reachnews.data.BaseURLDefaults
import com.tangsong404.reachnews.data.ChannelColorStoring
import com.tangsong404.reachnews.data.CredentialProviding
import com.tangsong404.reachnews.data.EncryptedCredentials
import com.tangsong404.reachnews.data.PreferencesStoring
import com.tangsong404.reachnews.data.SavedBriefsStoring
import com.tangsong404.reachnews.data.SharedPrefsChannelColors
import com.tangsong404.reachnews.data.SharedPrefsPreferences
import com.tangsong404.reachnews.data.SharedPrefsSavedBriefs
import com.tangsong404.reachnews.design.AppearanceMode
import com.tangsong404.reachnews.design.ReaderStyle
import com.tangsong404.reachnews.design.ThemeTint
import com.tangsong404.reachnews.domain.Brief
import com.tangsong404.reachnews.domain.Channel
import com.tangsong404.reachnews.domain.LanguagePreference
import com.tangsong404.reachnews.state.AskAgentStore
import com.tangsong404.reachnews.state.AskStore
import com.tangsong404.reachnews.state.BriefDetailStore
import com.tangsong404.reachnews.state.BriefFeedStore
import com.tangsong404.reachnews.state.ChannelColorStore
import com.tangsong404.reachnews.state.ChannelEditor
import com.tangsong404.reachnews.state.ChannelStore
import com.tangsong404.reachnews.state.ConnectorStore
import com.tangsong404.reachnews.state.SavedStore
import com.tangsong404.reachnews.state.SessionStore
import com.tangsong404.reachnews.state.SettingsStore
import java.util.Locale

@Stable
class AppEnvironment(
    private val baseClient: APIClient,
    credentials: CredentialProviding,
    val preferences: PreferencesStoring,
    savedStorage: SavedBriefsStoring,
    channelColorStorage: ChannelColorStoring
) {
    lateinit var session: SessionStore
        private set
    val feed: BriefFeedStore
    val channels: ChannelStore
    private var connectorStoreRef: ConnectorStore? = null
    val connectors: ConnectorStore get() = connectorStoreRef ?: error("ConnectorStore not ready")
    val saved: SavedStore
    val settings: SettingsStore
    val channelColors: ChannelColorStore

    var languagePreferenceRaw by mutableStateOf(preferences.languagePreference)
        private set

    var textScale by mutableStateOf(preferences.textScale)
        private set

    var appearanceMode by mutableStateOf(AppearanceMode.fromRaw(preferences.appearanceMode))
        private set

    var readerStyle by mutableStateOf(ReaderStyle.fromRaw(preferences.readerStyle))
        private set

    var themeTint by mutableStateOf(ThemeTint.fromRaw(preferences.themeTint))
        private set

    fun updateTextScale(scale: Float) {
        val clamped = scale.coerceIn(0.85f, 1.3f)
        preferences.textScale = clamped
        textScale = clamped
    }

    fun updateAppearanceMode(mode: AppearanceMode) {
        preferences.appearanceMode = mode.rawValue
        appearanceMode = mode
    }

    fun updateReaderStyle(style: ReaderStyle) {
        preferences.readerStyle = style.rawValue
        readerStyle = style
    }

    fun updateThemeTint(tint: ThemeTint) {
        preferences.themeTint = tint.rawValue
        themeTint = tint
    }

    private val client: APIClient
    private val credentialsRef: CredentialProviding = credentials
    private var cachedAgentStore: AskAgentStore? = null

    init {
        session = SessionStore(
            credentials = credentials,
            preferences = preferences,
            makeClient = { url ->
                baseClient.withBaseURL(url).withUnauthorizedHandler {
                    session.handleUnauthorized()
                }
            },
            onScopeChanged = {
                connectorStoreRef?.clear()
            }
        )
        client = baseClient.withUnauthorizedHandler {
            session.handleUnauthorized()
        }
        feed = BriefFeedStore(client = client, preferences = preferences)
        channels = ChannelStore(client = client)
        connectorStoreRef = ConnectorStore {
            client.withBaseURL(session.resolvedBaseURL)
        }
        saved = SavedStore(storage = savedStorage)
        settings = SettingsStore(client = client)
        channelColors = ChannelColorStore(storage = channelColorStorage)
    }

    fun updateLanguagePreference(preference: LanguagePreference) {
        preferences.languagePreference = preference.rawValue
        languagePreferenceRaw = preference.rawValue
    }

    val currentLocale: Locale
        get() = LanguagePreference.fromRaw(languagePreferenceRaw).resolveLocale()

    fun makeDetailStore(brief: Brief): BriefDetailStore =
        BriefDetailStore(brief = brief, client = client.withBaseURL(session.resolvedBaseURL))

    fun makeAskStore(briefID: String): AskStore =
        AskStore(briefID = briefID, client = client.withBaseURL(session.resolvedBaseURL))

    fun makeAgentStore(): AskAgentStore {
        cachedAgentStore?.let { return it }
        val api = AskAgentAPIClient(baseURL = session.resolvedBaseURL, credentials = credentialsRef)
        return AskAgentStore(api = api).also { cachedAgentStore = it }
    }

    fun makeChannelEditor(channel: Channel): ChannelEditor =
        ChannelEditor(original = channel, client = client.withBaseURL(session.resolvedBaseURL))

    companion object {
        fun live(context: Context): AppEnvironment {
            val appContext = context.applicationContext
            val preferences = SharedPrefsPreferences(appContext)
            val credentials = EncryptedCredentials(appContext)
            val baseURL = BaseURLDefaults.parse(preferences.baseURLString) ?: BaseURLDefaults.HOST
            val client = APIClient(baseURL = baseURL, credentials = credentials)
            return AppEnvironment(
                baseClient = client,
                credentials = credentials,
                preferences = preferences,
                savedStorage = SharedPrefsSavedBriefs(appContext),
                channelColorStorage = SharedPrefsChannelColors(appContext)
            )
        }
    }
}

val LocalAppEnvironment = compositionLocalOf<AppEnvironment> {
    error("AppEnvironment not provided")
}

val LocalAppLocale = compositionLocalOf<Locale> {
    Locale.getDefault()
}
