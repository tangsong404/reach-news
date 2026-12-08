package com.tangsong404.reachnews.data

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import com.tangsong404.reachnews.domain.LanguagePreference
import java.time.Instant

// MARK: - 凭证存取协议

interface CredentialProviding {
    fun token(): String?
    fun store(token: String)
    fun clearToken()
    fun expiresAt(): Instant?
    fun store(expiresAt: Instant)
}

class EmptyTokenException : IllegalArgumentException("Empty token")

class EncryptedCredentials(context: Context) : CredentialProviding {
    private val prefs: SharedPreferences = runCatching {
        val masterKey = MasterKey.Builder(context)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context,
            "reach_news_credentials",
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )
    }.getOrElse {
        context.getSharedPreferences("reach_news_credentials_fallback", Context.MODE_PRIVATE)
    }

    private val metaPrefs: SharedPreferences =
        context.getSharedPreferences("reach_news_credential_meta", Context.MODE_PRIVATE)

    override fun token(): String? = prefs.getString(KEY_TOKEN, null)

    override fun store(token: String) {
        val trimmed = token.trim()
        if (trimmed.isEmpty()) throw EmptyTokenException()
        prefs.edit().putString(KEY_TOKEN, trimmed).apply()
    }

    override fun clearToken() {
        prefs.edit().remove(KEY_TOKEN).apply()
        metaPrefs.edit().remove(KEY_EXPIRES_AT).apply()
    }

    override fun expiresAt(): Instant? {
        val millis = metaPrefs.getLong(KEY_EXPIRES_AT, 0L)
        return if (millis > 0L) Instant.ofEpochMilli(millis) else null
    }

    override fun store(expiresAt: Instant) {
        metaPrefs.edit().putLong(KEY_EXPIRES_AT, expiresAt.toEpochMilli()).apply()
    }

    companion object {
        private const val KEY_TOKEN = "session_token"
        private const val KEY_EXPIRES_AT = "session_expires_at"
    }
}

class TemporaryCredentials(private val value: String) : CredentialProviding {
    override fun token(): String = value
    override fun store(token: String) {}
    override fun clearToken() {}
    override fun expiresAt(): Instant? = null
    override fun store(expiresAt: Instant) {}
}

// MARK: - 应用偏好

interface PreferencesStoring {
    var baseURLString: String
    var languagePreference: String
    var lastSeenAt: Instant?
    var textScale: Float
        get() = 1.0f
        set(_) {}
    var appearanceMode: String
        get() = "system"
        set(_) {}
    var readerStyle: String
        get() = "editorial"
        set(_) {}
    var themeTint: String
        get() = "ink"
        set(_) {}
}

class SharedPrefsPreferences(context: Context) : PreferencesStoring {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("reach_news_preferences", Context.MODE_PRIVATE)

    override var baseURLString: String
        get() = prefs.getString(KEY_BASE_URL, null) ?: BaseURLDefaults.HOST
        set(value) = prefs.edit().putString(KEY_BASE_URL, value).apply()

    override var languagePreference: String
        get() = prefs.getString(KEY_LANGUAGE, null) ?: LanguagePreference.SYSTEM.rawValue
        set(value) = prefs.edit().putString(KEY_LANGUAGE, value).apply()

    override var lastSeenAt: Instant?
        get() {
            val millis = prefs.getLong(KEY_LAST_SEEN_AT, -1L)
            return if (millis >= 0L) Instant.ofEpochMilli(millis) else null
        }
        set(value) {
            if (value != null) {
                prefs.edit().putLong(KEY_LAST_SEEN_AT, value.toEpochMilli()).apply()
            } else {
                prefs.edit().remove(KEY_LAST_SEEN_AT).apply()
            }
        }

    override var textScale: Float
        get() = prefs.getFloat(KEY_TEXT_SCALE, 1.0f).coerceIn(0.85f, 1.3f)
        set(value) = prefs.edit().putFloat(KEY_TEXT_SCALE, value.coerceIn(0.85f, 1.3f)).apply()

    override var appearanceMode: String
        get() = prefs.getString(KEY_APPEARANCE_MODE, null) ?: "system"
        set(value) = prefs.edit().putString(KEY_APPEARANCE_MODE, value).apply()

    override var readerStyle: String
        get() = prefs.getString(KEY_READER_STYLE, null) ?: "editorial"
        set(value) = prefs.edit().putString(KEY_READER_STYLE, value).apply()

    override var themeTint: String
        get() = prefs.getString(KEY_THEME_TINT, null) ?: "ink"
        set(value) = prefs.edit().putString(KEY_THEME_TINT, value).apply()

    companion object {
        private const val KEY_BASE_URL = "preferences.baseURL"
        private const val KEY_LANGUAGE = "preferences.language"
        private const val KEY_LAST_SEEN_AT = "polling.baseline.lastSeenAt"
        private const val KEY_TEXT_SCALE = "preferences.textScale"
        private const val KEY_APPEARANCE_MODE = "preferences.appearanceMode"
        private const val KEY_READER_STYLE = "preferences.readerStyle"
        private const val KEY_THEME_TINT = "preferences.themeTint"
    }
}

// MARK: - 频道颜色（仅本机）

interface ChannelColorStoring {
    val assignments: Map<String, Int>
    fun setColorIndex(index: Int, forChannelID: String)
    fun colorIndex(forChannelID: String): Int?
    fun remove(channelID: String)
}

class SharedPrefsChannelColors(context: Context) : ChannelColorStoring {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("reach_news_channel_colors", Context.MODE_PRIVATE)

    override val assignments: Map<String, Int>
        get() = prefs.all.mapNotNull { (k, v) ->
            (v as? Number)?.toInt()?.let { k to it }
        }.toMap()

    override fun setColorIndex(index: Int, forChannelID: String) {
        prefs.edit().putInt(forChannelID, index).apply()
    }

    override fun colorIndex(forChannelID: String): Int? =
        if (prefs.contains(forChannelID)) prefs.getInt(forChannelID, 0) else null

    override fun remove(channelID: String) {
        prefs.edit().remove(channelID).apply()
    }
}

// MARK: - 本机收藏

interface SavedBriefsStoring {
    val savedBriefIDs: Set<String>
    fun toggle(briefID: String): Set<String>
}

class SharedPrefsSavedBriefs(context: Context) : SavedBriefsStoring {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("reach_news_saved_briefs", Context.MODE_PRIVATE)

    override val savedBriefIDs: Set<String>
        get() = prefs.getStringSet(KEY_SAVED, emptySet()).orEmpty().toSet()

    override fun toggle(briefID: String): Set<String> {
        val next = savedBriefIDs.toMutableSet()
        if (!next.add(briefID)) {
            next.remove(briefID)
        }
        prefs.edit().putStringSet(KEY_SAVED, next).apply()
        return next
    }

    companion object {
        private const val KEY_SAVED = "saved.briefs"
    }
}
