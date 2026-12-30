package io.github.yoim1ya2.renaicampus.auth

import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * `renai_campus/jwxt_credentials` 独立 MethodChannel 桥接层。
 *
 * 仅持有 applicationContext，不触碰既有 `newclass/native` 通道契约，
 * 绝不通过日志或错误文案泄露学号或密码。
 */
internal class JwxtCredentialBridge(context: Context) {

    private val store = JwxtCredentialStore(context.applicationContext)

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "loadCredentials" -> handleLoadCredentials(result)
                "saveCredentials" -> handleSaveCredentials(call, result)
                "clearCredentials" -> handleClearCredentials(call, result)
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            try {
                result.error("internal_error", "credential store failure", null)
            } catch (_: Exception) {
                // Result already replied or channel detached.
            }
        }
    }

    private fun handleLoadCredentials(result: MethodChannel.Result) {
        val creds = store.loadCredentials()
        result.success(
            linkedMapOf<String, Any?>(
                "rememberPassword" to creds.rememberPassword,
                "studentId" to creds.studentId,
                "password" to creds.password,
            ),
        )
    }

    private fun handleSaveCredentials(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *>
        if (args == null) {
            result.error("bad_args", "invalid arguments", null)
            return
        }
        val rawRemember = args["rememberPassword"]
        if (rawRemember != null && rawRemember !is Boolean) {
            result.error("bad_args", "invalid arguments", null)
            return
        }
        val rawStudentId = args["studentId"]
        if (rawStudentId != null && rawStudentId !is String) {
            result.error("bad_args", "invalid arguments", null)
            return
        }
        val rawPassword = args["password"]
        if (rawPassword != null && rawPassword !is String) {
            result.error("bad_args", "invalid arguments", null)
            return
        }
        val rememberPassword = rawRemember as? Boolean ?: true
        val saved = store.saveCredentials(
            studentId = rawStudentId as? String,
            password = rawPassword as? String,
            rememberPassword = rememberPassword,
        )
        result.success(saved)
    }

    private fun handleClearCredentials(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments
        if (args != null && args !is Map<*, *>) {
            result.error("bad_args", "invalid arguments", null)
            return
        }
        val rawClearRememberFlag = (args as? Map<*, *>)?.get("clearRememberFlag")
        if (rawClearRememberFlag != null && rawClearRememberFlag !is Boolean) {
            result.error("bad_args", "invalid arguments", null)
            return
        }
        val clearRememberFlag = rawClearRememberFlag as? Boolean ?: false
        val cleared = store.clearCredentials(clearRememberFlag = clearRememberFlag)
        result.success(cleared)
    }

    companion object {
        const val CHANNEL = "renai_campus/jwxt_credentials"
    }
}
