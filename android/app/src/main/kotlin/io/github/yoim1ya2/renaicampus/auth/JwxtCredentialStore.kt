package io.github.yoim1ya2.renaicampus.auth

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * 教务登录凭据状态快照。
 *
 * 严禁在 [toString] 中暴露任何学号或密码内容。
 */
data class JwxtCredentials(
    val rememberPassword: Boolean,
    val studentId: String?,
    val password: String?,
) {
    override fun toString(): String =
        "JwxtCredentials(rememberPassword=$rememberPassword, hasCredentials=${!studentId.isNullOrBlank() && !password.isNullOrBlank()})"
}

/**
 * 教务学号/密码的本机 Android Keystore AES-256-GCM 加密存储。
 *
 * 设计约束：
 * - 使用独立的 AndroidKeyStore key alias 与私有 SharedPreferences，完全隔离于水码/快递模块；
 * - 学号与密码打包为 JSON 后整体 AES-GCM 加密落盘，绝不以明文写入 SharedPreferences；
 * - 解密或 Keystore 密钥失效/密文损坏时静默自愈清理损坏数据并返回空凭据，绝不崩溃；
 * - 绝不通过 Logcat 输出学号、密码或密文。
 */
internal class JwxtCredentialStore(context: Context) {

    private val appContext: Context = context.applicationContext
    private val prefs: SharedPreferences =
        appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Synchronized
    fun loadCredentials(): JwxtCredentials {
        val remember = readRememberPasswordFlag()
        if (!remember) {
            removeEncryptedPayloadQuietly()
            return JwxtCredentials(rememberPassword = false, studentId = null, password = null)
        }
        val encoded = runCatching { prefs.getString(KEY_ENCRYPTED_PAYLOAD, null) }.getOrNull()
        if (encoded.isNullOrBlank()) {
            return JwxtCredentials(rememberPassword = true, studentId = null, password = null)
        }
        return try {
            val plaintext = decryptPayload(encoded)
            val json = JSONObject(plaintext)
            val studentId = json.optString(JSON_STUDENT_ID, "").trim()
            val password = json.optString(JSON_PASSWORD, "")
            if (studentId.isEmpty() || password.isEmpty()) {
                removeEncryptedPayloadQuietly()
                JwxtCredentials(rememberPassword = true, studentId = null, password = null)
            } else {
                JwxtCredentials(
                    rememberPassword = true,
                    studentId = studentId,
                    password = password,
                )
            }
        } catch (_: Exception) {
            // Keystore 密钥失效、锁屏变更或密文损坏：静默自愈清理，不崩溃、不打印敏感信息。
            healCorruptedStorageQuietly()
            JwxtCredentials(rememberPassword = true, studentId = null, password = null)
        }
    }

    @Synchronized
    fun saveCredentials(
        studentId: String?,
        password: String?,
        rememberPassword: Boolean,
    ): Boolean {
        val normalizedId = studentId?.trim().orEmpty()
        val rawPassword = password.orEmpty()

        if (!rememberPassword) {
            return runCatching {
                prefs.edit()
                    .putBoolean(KEY_REMEMBER_PASSWORD, false)
                    .remove(KEY_ENCRYPTED_PAYLOAD)
                    .commit()
            }.getOrDefault(false)
        }

        // 仅持久化记住密码开关状态，凭据不完整时清除已有密文而不写入半残凭据。
        if (normalizedId.isEmpty() || rawPassword.isEmpty()) {
            return runCatching {
                prefs.edit()
                    .putBoolean(KEY_REMEMBER_PASSWORD, true)
                    .remove(KEY_ENCRYPTED_PAYLOAD)
                    .commit()
            }.getOrDefault(false)
        }

        val payloadJson = JSONObject().apply {
            put(JSON_STUDENT_ID, normalizedId)
            put(JSON_PASSWORD, rawPassword)
        }.toString()

        // 第 1 次：常规使用既有或新建的独立 Keystore 密钥加密落盘。
        val firstEncrypted = runCatching { encryptPayload(payloadJson) }.getOrNull()
        if (firstEncrypted != null) {
            return runCatching {
                prefs.edit()
                    .putBoolean(KEY_REMEMBER_PASSWORD, true)
                    .putString(KEY_ENCRYPTED_PAYLOAD, firstEncrypted)
                    .commit()
            }.getOrDefault(false)
        }

        // 第 2 次：Keystore 密钥损坏时，仅删除本模块独立 alias 与旧密文后自愈重建一次。
        healCorruptedStorageQuietly()
        val rebuiltEncrypted = runCatching { encryptPayload(payloadJson) }.getOrNull()
        if (rebuiltEncrypted != null) {
            return runCatching {
                prefs.edit()
                    .putBoolean(KEY_REMEMBER_PASSWORD, true)
                    .putString(KEY_ENCRYPTED_PAYLOAD, rebuiltEncrypted)
                    .commit()
            }.getOrDefault(false)
        }

        // 极端 ROM Keystore 完全不可用：严禁明文降级落盘，仅记录偏好状态并清理旧密文。
        runCatching {
            prefs.edit()
                .putBoolean(KEY_REMEMBER_PASSWORD, true)
                .remove(KEY_ENCRYPTED_PAYLOAD)
                .commit()
        }
        return false
    }

    @Synchronized
    fun clearCredentials(clearRememberFlag: Boolean = false): Boolean {
        return runCatching {
            val editor = prefs.edit().remove(KEY_ENCRYPTED_PAYLOAD)
            if (clearRememberFlag) {
                editor.remove(KEY_REMEMBER_PASSWORD)
            }
            editor.commit()
        }.getOrDefault(false)
    }

    private fun readRememberPasswordFlag(): Boolean {
        return runCatching {
            if (prefs.contains(KEY_REMEMBER_PASSWORD)) {
                prefs.getBoolean(KEY_REMEMBER_PASSWORD, true)
            } else {
                true
            }
        }.getOrDefault(true)
    }

    private fun encryptPayload(plaintext: String): String {
        val secretKey = getOrCreateSecretKey()
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey)
        val iv = cipher.iv
        require(iv != null && iv.size == GCM_IV_LENGTH_BYTES) { "Invalid GCM IV" }
        val cipherText = cipher.doFinal(plaintext.toByteArray(Charsets.UTF_8))
        val combined = ByteArray(1 + iv.size + cipherText.size)
        combined[0] = FORMAT_VERSION
        System.arraycopy(iv, 0, combined, 1, iv.size)
        System.arraycopy(cipherText, 0, combined, 1 + iv.size, cipherText.size)
        return Base64.encodeToString(combined, Base64.NO_WRAP)
    }

    private fun decryptPayload(encoded: String): String {
        val combined = Base64.decode(encoded, Base64.NO_WRAP)
        require(combined.size > 1 + GCM_IV_LENGTH_BYTES + GCM_TAG_LENGTH_BYTES) {
            "Malformed ciphertext"
        }
        require(combined[0] == FORMAT_VERSION) { "Unsupported ciphertext version" }
        val iv = combined.copyOfRange(1, 1 + GCM_IV_LENGTH_BYTES)
        val cipherText = combined.copyOfRange(1 + GCM_IV_LENGTH_BYTES, combined.size)
        val secretKey = loadExistingSecretKey()
            ?: throw IllegalStateException("Keystore key missing")
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, secretKey, GCMParameterSpec(GCM_TAG_LENGTH_BITS, iv))
        val plainBytes = cipher.doFinal(cipherText)
        return String(plainBytes, Charsets.UTF_8)
    }

    private fun loadExistingSecretKey(): SecretKey? {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        if (!keyStore.containsAlias(KEY_ALIAS)) return null
        return keyStore.getKey(KEY_ALIAS, null) as? SecretKey
    }

    private fun getOrCreateSecretKey(): SecretKey {
        loadExistingSecretKey()?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(AES_KEY_SIZE_BITS)
            .setRandomizedEncryptionRequired(true)
            .build()
        generator.init(spec)
        return generator.generateKey()
    }

    private fun removeEncryptedPayloadQuietly() {
        runCatching {
            prefs.edit().remove(KEY_ENCRYPTED_PAYLOAD).commit()
        }
    }

    private fun healCorruptedStorageQuietly() {
        removeEncryptedPayloadQuietly()
        runCatching {
            val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
            if (keyStore.containsAlias(KEY_ALIAS)) {
                keyStore.deleteEntry(KEY_ALIAS)
            }
        }
    }

    companion object {
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "renai_campus_jwxt_cred_aes_v1"
        private const val PREFS_NAME = "renai_jwxt_credentials_v1"
        private const val KEY_REMEMBER_PASSWORD = "remember_password"
        private const val KEY_ENCRYPTED_PAYLOAD = "encrypted_payload"

        private const val JSON_STUDENT_ID = "studentId"
        private const val JSON_PASSWORD = "password"

        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val AES_KEY_SIZE_BITS = 256
        private const val GCM_IV_LENGTH_BYTES = 12
        private const val GCM_TAG_LENGTH_BITS = 128
        private const val GCM_TAG_LENGTH_BYTES = GCM_TAG_LENGTH_BITS / 8
        private const val FORMAT_VERSION: Byte = 1
    }
}
