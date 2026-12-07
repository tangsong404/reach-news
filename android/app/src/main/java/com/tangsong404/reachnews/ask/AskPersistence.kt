package com.tangsong404.reachnews.ask

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File
import java.security.KeyStore
import java.security.MessageDigest
import java.time.Instant
import java.util.concurrent.TimeUnit
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** All credentials and pending content are private, authenticated-encrypted and excluded from backup. */
class AskEncryptedFile(context: Context, name: String) {
    private val file = AtomicFile(File(context.noBackupFilesDir, name))
    private val alias = "reachnews-private-v1"
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    @Synchronized fun read(): JsonObject? {
        if (!file.baseFile.exists()) return null
        check(file.baseFile.length() <= 1_100_000) { "journal_too_large" }
        val bytes = file.openRead().use { it.readBytes() }
        require(bytes.size > 12)
        val plain = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0,12))) }.doFinal(bytes.copyOfRange(12,bytes.size))
        return Json.parseToJsonElement(plain.decodeToString()).jsonObject
    }
    @Synchronized fun write(value: JsonObject?) {
        if (value == null) { file.delete(); return }
        val bytes = value.toString().toByteArray(); require(bytes.size <= 1_000_000)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val encrypted = cipher.iv + cipher.doFinal(bytes)
        val stream = file.startWrite()
        try { stream.write(encrypted); file.finishWrite(stream) } catch (e: Throwable) { file.failWrite(stream); throw e }
    }
}

class AndroidAskJournal(context: Context, identity: String) : AskJournal {
    private val name = MessageDigest.getInstance("SHA-256").digest(identity.toByteArray()).joinToString("") { "%02x".format(it) }
    private val storage = AskEncryptedFile(context, "ask-pending-$name.bin")
    override fun read() = storage.read()
    override fun write(record: JsonObject?) = storage.write(record)
}

data class AskSession(val baseUrl: String, val token: String, val expiresAt: String, val userName: String) {
    fun valid() = runCatching { Instant.parse(expiresAt).isAfter(Instant.now()) }.getOrDefault(false)
    fun json() = buildJsonObject { put("baseUrl", baseUrl); put("token", token); put("expiresAt", expiresAt); put("userName", userName) }
}

class AskSessions(context: Context) {
    private val storage = AskEncryptedFile(context, "session.bin")
    private var blockedUntil = 0L
    fun restored(): AskSession? {
        val row = storage.read() ?: return null
        return AskSession(row.text("baseUrl"), row.text("token"), row.text("expiresAt"), row.text("userName")).takeIf { it.valid() } ?: run { clear(); null }
    }
    fun clear() { storage.write(null) }
    suspend fun register(nickname: String, email: String, password: String, passwordConfirm: String, inviteCode: String): AskSession = withContext(Dispatchers.IO) {
        require(nickname.isNotBlank() && email.isNotBlank() && password.length >= 8 && password == passwordConfirm)
        val url = "https://reachapi.niuma.art/api/v1/register".toHttpUrl()
        val request = Request.Builder().url(url).header("Accept", "application/json").header("Cache-Control", "no-store")
            .post(buildJsonObject { put("nickname", nickname); put("email", email); put("password", password); put("passwordConfirm", passwordConfirm); put("inviteCode", if (inviteCode.isBlank()) JsonNull else JsonPrimitive(inviteCode)) }.toString().toRequestBody("application/json".toMediaType())).build()
        OkHttpClient.Builder().followRedirects(false).followSslRedirects(false).callTimeout(25, TimeUnit.SECONDS).build().newCall(request).execute().use { response ->
            val body = response.body?.string().orEmpty(); val row = runCatching { Json.parseToJsonElement(body).jsonObject }.getOrElse { throw AskFailure("registration_failed", response.code) }
            if (response.code !in 200..299) throw AskFailure(row["error"]?.jsonObject?.get("code")?.jsonPrimitive?.content ?: "registration_failed", response.code)
            val session = AskSession(url.newBuilder().encodedPath("/").build().toString(), row.text("token"), row.text("expiresAt"), (row["user"] as? JsonObject)?.optionalText("name") ?: nickname)
            check(session.valid() && session.token.isNotBlank()) { "invalid_session" }; storage.write(session.json()); session
        }
    }
    suspend fun login(baseUrl: String, user: String, password: String): AskSession = withContext(Dispatchers.IO) {
        if (android.os.SystemClock.elapsedRealtime() < blockedUntil) throw AskFailure("too_many_attempts")
        val url = baseUrl.toHttpUrl()
        require(url.scheme == "https" && url.username.isEmpty() && url.password.isEmpty()) { "https_required" }
        val request = Request.Builder().url(url.newBuilder().encodedPath("/api/v1/login").query(null).fragment(null).build())
            .header("Accept", "application/json").header("Cache-Control", "no-store")
            .post(buildJsonObject { put("username", user); put("password", password) }.toString().toRequestBody("application/json".toMediaType())).build()
        val client = OkHttpClient.Builder().followRedirects(false).followSslRedirects(false).callTimeout(25, TimeUnit.SECONDS).build()
        client.newCall(request).execute().use { response ->
            if (response.code == 429) { blockedUntil = android.os.SystemClock.elapsedRealtime() + 300_000; throw AskFailure("too_many_attempts",429) }
            if (response.code != 200) throw AskFailure("login_failed", response.code)
            val source = response.body?.source() ?: throw AskFailure("empty_response")
            if (source.request(100_001)) throw AskFailure("response_too_large")
            val row = Json.parseToJsonElement(source.readUtf8()).jsonObject
            val session = AskSession(url.newBuilder().encodedPath("/").query(null).fragment(null).build().toString(), row.text("token"), row.text("expiresAt"), (row["user"] as? JsonObject)?.optionalText("name") ?: user)
            check(session.valid() && session.token.isNotBlank() && session.token.none { it.isISOControl() }) { "invalid_session" }
            storage.write(session.json()); session
        }
    }
}
