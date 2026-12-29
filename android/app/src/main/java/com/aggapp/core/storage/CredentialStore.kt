package com.aggapp.core.storage

import android.content.Context
import android.util.Base64
import com.aggapp.platform.api.AppLog
import org.json.JSONObject

/**
 * 凭据加密落盘（README §3.2 :core:storage）。
 * Keystore 主密钥 + EncryptedSharedPreferences（经 SafeEncryptedPrefs 兜底自愈）；值序列化为 JSON（token + extra）。
 */
class CredentialStore(context: Context) {

    private val prefs = SafeEncryptedPrefs.open(context, "agg_credentials").prefs

    fun save(cred: SavedCredential) {
        runCatching {
            val json = JSONObject().apply {
                put("token", cred.token)
                put("capturedAt", cred.capturedAt)
                val extra = JSONObject()
                cred.extra.forEach { (k, v) -> extra.put(k, v) }
                put("extra", extra)
            }
            prefs.edit().putString(cred.platform, json.toString()).apply()
        }.onFailure { e ->
            AppLog.w("CredentialStore", "save failed for ${cred.platform} (${e.javaClass.simpleName})")
        }
    }

    fun load(platform: String): SavedCredential? = try {
        val raw = prefs.getString(platform, null) ?: return null
        val json = JSONObject(raw)
        val extraJson = json.optJSONObject("extra") ?: JSONObject()
        val extra = buildMap { for (k in extraJson.keys()) put(k, extraJson.getString(k)) }
        SavedCredential(
            platform = platform,
            token = json.getString("token"),
            extra = extra,
            capturedAt = json.getLong("capturedAt"),
        )
    } catch (e: Exception) {
        null
    }

    fun clear(platform: String) {
        runCatching {
            prefs.edit().remove(platform).apply()
        }.onFailure { e ->
            AppLog.w("CredentialStore", "clear failed for $platform (${e.javaClass.simpleName})")
        }
    }
}

data class SavedCredential(
    val platform: String,
    val token: String,
    val extra: Map<String, String>,
    val capturedAt: Long,
)

/** Base64 工具（调试展示用，不用于安全） */
fun b64(s: String): String = Base64.encodeToString(s.toByteArray(), Base64.NO_WRAP)
