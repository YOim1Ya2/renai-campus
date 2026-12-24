package io.github.yoim1ya2.renaicampus.water

import android.content.Context
import android.net.Uri

internal class WaterCodePrefs(context: Context) {
    private val prefs = context.getSharedPreferences("renai_water_code_prefs", Context.MODE_PRIVATE)

    fun getUrl(): String? = validatedUrl(prefs.getString("saved_url", null))

    fun saveUrl(raw: String): Boolean {
        val url = validatedUrl(raw) ?: return false
        return prefs.edit().putString("saved_url", url).commit()
    }

    fun clearUrl(): Boolean = prefs.edit().remove("saved_url").commit()

    companion object {
        fun validatedUrl(raw: String?): String? {
            val url = raw?.trim() ?: return null
            if (url.any { it.isWhitespace() || it.isISOControl() || it == '\\' }) return null
            val uri = Uri.parse(url).normalizeScheme()
            if (uri.scheme !in setOf("http", "https") || uri.host.isNullOrBlank()) return null
            return uri.toString()
        }
    }
}
