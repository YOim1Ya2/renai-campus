package com.aggapp.core.storage

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import com.aggapp.platform.api.AppLog
import java.io.File
import java.security.KeyStore
import java.util.concurrent.ConcurrentHashMap

/**
 * 带 Keystore 损坏自愈与进程级复用的加密 SharedPreferences 工厂。
 *
 * 恢复策略（逐级降级，绝不抛出未捕获崩溃，绝不打印任何凭据/URL 内容）：
 * 1. 正常使用 AndroidKeyStore MasterKey 打开 EncryptedSharedPreferences；
 * 2. 若因 ROM 升级 / 锁屏重置 / 备份恢复导致解密或 Keyset 损坏，先仅清理当前损坏的 prefs 文件并重试（避免波及其他加密文件）；
 * 3. 若仍失败，再清理 AndroidKeyStore 中的损坏 MasterKey 别名并重试一次重建；
 * 4. 若极端机型 Keystore 完全不可用，安全降级为进程内存存储（不写明文到磁盘，不崩溃）。
 */
object SafeEncryptedPrefs {

    private const val TAG = "SafeEncryptedPrefs"
    private const val ANDROID_KEYSTORE = "AndroidKeyStore"

    data class Handle(
        val prefs: SharedPreferences,
        val encrypted: Boolean,
        val persistent: Boolean,
    )

    private val cache = ConcurrentHashMap<String, Handle>()
    private val lock = Any()

    fun open(context: Context, fileName: String): Handle {
        cache[fileName]?.let { return it }
        synchronized(lock) {
            cache[fileName]?.let { return it }
            val app = context.applicationContext
            val handle = openInternal(app, fileName)
            cache[fileName] = handle
            return handle
        }
    }

    private fun openInternal(app: Context, fileName: String): Handle {
        // 第 1 次：常规打开
        try {
            return Handle(createEncrypted(app, fileName), encrypted = true, persistent = true)
        } catch (first: Exception) {
            AppLog.w(TAG, "Encrypted prefs [$fileName] init failed (${first.javaClass.simpleName}); resetting prefs file")
        }

        // 第 2 次：仅清理当前损坏的 prefs 文件后重试，尽量不影响共用 MasterKey 的其他加密文件
        deletePrefsFile(app, fileName)
        try {
            return Handle(createEncrypted(app, fileName), encrypted = true, persistent = true)
        } catch (second: Exception) {
            AppLog.w(TAG, "Encrypted prefs [$fileName] retry failed (${second.javaClass.simpleName}); resetting MasterKey")
        }

        // 第 3 次：清理损坏的 MasterKey 别名 + prefs 文件后重建
        deleteDefaultMasterKey()
        deletePrefsFile(app, fileName)
        try {
            return Handle(createEncrypted(app, fileName), encrypted = true, persistent = true)
        } catch (third: Exception) {
            AppLog.e(TAG, "Encrypted prefs [$fileName] unavailable after reset (${third.javaClass.simpleName}); falling back to memory")
        }

        // 极端 ROM Keystore 完全不可用：内存降级，绝不写明文落盘也不崩溃
        return Handle(InMemorySharedPreferences(), encrypted = false, persistent = false)
    }

    private fun createEncrypted(app: Context, fileName: String): SharedPreferences {
        val masterKey = MasterKey.Builder(app)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        return EncryptedSharedPreferences.create(
            app,
            fileName,
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }

    private fun deletePrefsFile(app: Context, fileName: String) {
        runCatching { app.deleteSharedPreferences(fileName) }
        runCatching {
            val file = File(app.applicationInfo.dataDir, "shared_prefs/$fileName.xml")
            if (file.exists()) file.delete()
        }
    }

    private fun deleteDefaultMasterKey() {
        runCatching {
            val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE)
            keyStore.load(null)
            if (keyStore.containsAlias(MasterKey.DEFAULT_MASTER_KEY_ALIAS)) {
                keyStore.deleteEntry(MasterKey.DEFAULT_MASTER_KEY_ALIAS)
            }
        }
    }

    /** 仅用于极端机型 Keystore 完全不可用时的安全降级，不向磁盘落盘任何明文。 */
    private class InMemorySharedPreferences : SharedPreferences {
        private val map = ConcurrentHashMap<String, Any>()

        override fun getAll(): MutableMap<String, *> = HashMap(map)

        override fun getString(key: String?, defValue: String?): String? =
            if (key == null) defValue else (map[key] as? String) ?: defValue

        @Suppress("UNCHECKED_CAST")
        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? {
            if (key == null) return defValues
            val set = map[key] as? Set<String> ?: return defValues
            return HashSet(set)
        }

        override fun getInt(key: String?, defValue: Int): Int =
            if (key == null) defValue else (map[key] as? Int) ?: defValue

        override fun getLong(key: String?, defValue: Long): Long =
            if (key == null) defValue else (map[key] as? Long) ?: defValue

        override fun getFloat(key: String?, defValue: Float): Float =
            if (key == null) defValue else (map[key] as? Float) ?: defValue

        override fun getBoolean(key: String?, defValue: Boolean): Boolean =
            if (key == null) defValue else (map[key] as? Boolean) ?: defValue

        override fun contains(key: String?): Boolean = key != null && map.containsKey(key)

        override fun edit(): SharedPreferences.Editor = MemEditor(map)

        override fun registerOnSharedPreferenceChangeListener(
            listener: SharedPreferences.OnSharedPreferenceChangeListener?,
        ) = Unit

        override fun unregisterOnSharedPreferenceChangeListener(
            listener: SharedPreferences.OnSharedPreferenceChangeListener?,
        ) = Unit

        private class MemEditor(
            private val target: ConcurrentHashMap<String, Any>,
        ) : SharedPreferences.Editor {
            private val updates = LinkedHashMap<String, Any?>()
            private var clearAll = false

            override fun putString(key: String?, value: String?): SharedPreferences.Editor = apply {
                if (key != null) updates[key] = value
            }

            override fun putStringSet(
                key: String?,
                values: MutableSet<String>?,
            ): SharedPreferences.Editor = apply {
                if (key != null) updates[key] = values?.let { HashSet(it) }
            }

            override fun putInt(key: String?, value: Int): SharedPreferences.Editor = apply {
                if (key != null) updates[key] = value
            }

            override fun putLong(key: String?, value: Long): SharedPreferences.Editor = apply {
                if (key != null) updates[key] = value
            }

            override fun putFloat(key: String?, value: Float): SharedPreferences.Editor = apply {
                if (key != null) updates[key] = value
            }

            override fun putBoolean(key: String?, value: Boolean): SharedPreferences.Editor = apply {
                if (key != null) updates[key] = value
            }

            override fun remove(key: String?): SharedPreferences.Editor = apply {
                if (key != null) updates[key] = null
            }

            override fun clear(): SharedPreferences.Editor = apply {
                clearAll = true
                updates.clear()
            }

            override fun commit(): Boolean {
                synchronized(target) {
                    if (clearAll) target.clear()
                    for ((k, v) in updates) {
                        if (v == null) target.remove(k) else target[k] = v
                    }
                }
                return true
            }

            override fun apply() {
                commit()
            }
        }
    }
}
