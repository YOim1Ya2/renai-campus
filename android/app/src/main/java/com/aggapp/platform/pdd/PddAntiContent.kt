package com.aggapp.platform.pdd

import android.annotation.SuppressLint
import android.content.Context
import android.os.Looper
import android.webkit.WebView
import android.webkit.WebViewClient
import com.aggapp.platform.api.AppLog
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.json.JSONObject
import kotlin.coroutines.resume

/**
 * PDD anti-content 生成器（pdd.md §3）：App 端无 jsdom，改用**隐藏 WebView** 跑逆向出的
 * fbeZ 模块（assets/pdd/module_fbeZ.js + module_8oxB.js，与 PC Node 实测脚本同源）。
 *
 * 链路：GET api.pinduoduo.com/api/server/_stm 取 server_time → WebView 内
 * `new C({serverTime}).messagePackSync()` → ~330 字符 anti-content（实测服务端不校验完整指纹，
 * 330 字符可通过，pdd.md §3.3）。
 *
 * 线程：WebView 须在主线程创建与 evaluate；结果经 suspendCancellableCoroutine 回调。
 * 由 :app AppModule 提供（传 applicationContext），本模块保持无 Hilt 依赖。
 */
class PddAntiContent(context: Context) {

    /** 只保留 Application 上下文，避免单例意外持有 Activity。 */
    private val appContext = context.applicationContext

    /** window.__ac / __acErr 只有一份，多个请求同时生成时串行执行。 */
    private val generateMutex = Mutex()

    /** 进程级单例持有，不随 Activity 销毁；仅主线程读写。 */
    private var webView: WebView? = null

    /** 页面脚本加载完成信号，防止冷启动未就绪时立即调 window.startAnti 空等 15 秒超时。 */
    private var pageReady: CompletableDeferred<Unit> = CompletableDeferred()

    /**
     * 进入原生快递页时在主线程预热。失败只记录日志，不阻断宿主；
     * 真正生成 anti-content 时会再次尝试，避免一次失败把初始化永久锁死。
     */
    fun prepare() {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            AppLog.w(TAG, "WebView 预热跳过：不在主线程")
            return
        }
        try {
            ensureWebView()
        } catch (e: Exception) {
            AppLog.w(TAG, "WebView 预初始化失败", e)
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun ensureWebView(): WebView {
        check(Looper.myLooper() == Looper.getMainLooper()) {
            "PddAntiContent 必须在主线程初始化 WebView"
        }
        webView?.let { return it }

        val ctx = appContext
        // 先完整读取资源；缺失时直接抛错，不留下“已开始初始化”的假状态。
        val shim = ctx.assets.open("pdd/module_8oxB.js").bufferedReader().use { it.readText() }
        val fbeZ = ctx.assets.open("pdd/module_fbeZ.js").bufferedReader().use {
            it.readText().trimStart().removePrefix("fbeZ:")
        }
        // 与 pdd/js/test_live.js 的 webpack 迷你注册表一致；genAntiContent 暴露到 window
        val html = buildString {
            append("<html><body><script>\n")
            append("var registry={};\n")
            append("function req(key){\n")
            append("  if(registry[key]) return registry[key].exports;\n")
            append("  var mod=registry[key]={i:key,l:false,exports:{}};\n")
            append("  if(key==='8oxB'){ new Function('e','t',").append(q(shim)).append(")(mod.exports,mod); }\n")
            append("  else { var make=new Function('return ('+").append(q(fbeZ)).append("+');'); make()(mod,mod.exports,req); }\n")
            append("  mod.l=true; return mod.exports;\n")
            append("}\n")
            append("window.__ac=null; window.__acErr=null;\n")
            append("window.startAnti = function(serverTime){\n")
            append("  window.__ac=null; window.__acErr=null;\n")
            append("  try{ var C=req('fbeZ'); new C({serverTime:String(serverTime)}).messagePackSync()\n")
            append("    .then(function(v){window.__ac=String(v)},\n")
            append("          function(e){window.__acErr=String(e)}); }catch(e){window.__acErr=String(e)}\n")
            append("};\n")
            append("</script></body></html>")
        }
        val wv = WebView(ctx)
        val readySignal = CompletableDeferred<Unit>()
        try {
            wv.settings.javaScriptEnabled = true
            wv.settings.domStorageEnabled = true
            wv.webViewClient = object : WebViewClient() {
                override fun onPageFinished(view: WebView?, url: String?) {
                    readySignal.complete(Unit)
                }
            }
            wv.loadDataWithBaseURL(BASE_URL, html, "text/html", "utf-8", null)
            pageReady = readySignal
            webView = wv
            return wv
        } catch (e: Exception) {
            // 创建/装载中途失败时释放半成品；下次调用会重新走完整初始化。
            runCatching { wv.stopLoading() }
            runCatching { wv.destroy() }
            webView = null
            throw e
        }
    }

    /** 生成一个 anti-content（~330 字符）。每次调用独立生成，失败抛 IllegalStateException。 */
    suspend fun generate(): String = withTimeout(20_000) {
        // 先在锁外获取 server_time（带明确连接/读取超时），避免弱网下持锁阻塞其他拼多多请求
        val serverTime = fetchServerTime()
        generateMutex.withLock {
            val (wv, ready) = withContext(Dispatchers.Main) { ensureWebView() to pageReady }
            withTimeout(5_000) { ready.await() }
            withContext(Dispatchers.Main) {
                // evaluateJavascript 不等待 Promise：先启动异步生成，再轮询 window.__ac
                wv.evaluateJavascript(
                    "window.startAnti(" + JSONObject.quote(serverTime) + ")", null,
                )
                val deadline = System.currentTimeMillis() + 15_000
                while (System.currentTimeMillis() < deadline) {
                    val r = suspendCancellableCoroutine<Pair<String?, String?>> { cont ->
                        wv.evaluateJavascript("window.__ac+'|'+(window.__acErr||'')") { v ->
                            val s = v?.trim()?.removeSurrounding("\"")?.unescapeJs().orEmpty()
                            val parts = s.split('|', limit = 2)
                            cont.resume(
                                parts[0].takeIf { it.isNotEmpty() && it != "null" && it.length > 50 } to
                                    parts.getOrNull(1)?.takeIf { it.isNotBlank() },
                            )
                        }
                    }
                    val (ac, err) = r
                    if (ac != null) return@withContext ac
                    if (!err.isNullOrBlank()) throw IllegalStateException("anti-content 生成失败: $err")
                    delay(150)
                }
                throw IllegalStateException("anti-content 生成超时")
            }
        }
    }

    /** GET api.pinduoduo.com/api/server/_stm → server_time（test_live.js 同款，失败退 Date.now()） */
    private suspend fun fetchServerTime(): String = withContext(Dispatchers.IO) {
        var conn: java.net.HttpURLConnection? = null
        try {
            conn = (java.net.URL("https://api.pinduoduo.com/api/server/_stm").openConnection() as java.net.HttpURLConnection).apply {
                connectTimeout = 5_000
                readTimeout = 5_000
                requestMethod = "GET"
            }
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            JSONObject(body).optString("server_time").takeIf { it.isNotBlank() }
                ?: System.currentTimeMillis().toString()
        } catch (_: Exception) {
            System.currentTimeMillis().toString()
        } finally {
            conn?.disconnect()
        }
    }

    private fun q(s: String): String = JSONObject.quote(s)

    private fun String.unescapeJs(): String = try {
        JSONObject("\"" + this + "\"").toString()
    } catch (_: Exception) {
        this
    }

    private companion object {
        const val TAG = "PddAntiContent"
        const val BASE_URL = "https://mdkd.pinduoduo.com/weixin/package" // pdd.md §3.3：URL 上下文必须一致
    }
}
