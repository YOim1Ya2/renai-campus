package io.github.yoim1ya2.renaicampus.icon

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * 接收系统桌面固定自定义快捷方式后的回调广播，确保 OriginOS 等国产桌面
 * 在收到非空 IntentSender 后能够正常完成快捷方式创建。
 */
class CustomShortcutPinnedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        val hasId = !intent?.getStringExtra(EXTRA_SHORTCUT_ID).isNullOrBlank()
        Log.d(TAG, "pinnedShortcutCallback received action=${intent?.action} hasId=$hasId")
    }

    companion object {
        const val ACTION_PINNED = "io.github.yoim1ya2.renaicampus.action.CUSTOM_SHORTCUT_PINNED"
        const val EXTRA_SHORTCUT_ID = "shortcut_id"
        private const val TAG = "RenaiAppIcon"
    }
}
