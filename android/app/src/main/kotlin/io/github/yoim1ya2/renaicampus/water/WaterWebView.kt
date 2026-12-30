package io.github.yoim1ya2.renaicampus.water

import android.annotation.SuppressLint
import android.view.ViewGroup
import android.webkit.ConsoleMessage
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient

private const val WATER_UA_SUFFIX =
    " ZJYXYwebviewbroswer ZJYXYAndroid tourCustomer/yunmaapp.NET/7.9.6"

@SuppressLint("SetJavaScriptEnabled")
@Suppress("DEPRECATION")
internal fun WebView.configureWaterPage() {
    settings.apply {
        javaScriptEnabled = true
        domStorageEnabled = true
        databaseEnabled = true
        mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
        allowFileAccess = false
        allowContentAccess = false
        val baseUa = userAgentString.orEmpty()
        if (!baseUa.contains("ZJYXYwebviewbroswer")) {
            userAgentString = baseUa.trimEnd() + WATER_UA_SUFFIX
        }
    }
    CookieManager.getInstance().apply {
        setAcceptCookie(true)
        setAcceptThirdPartyCookies(this@configureWaterPage, true)
    }
}

internal open class WaterPageClient : WebViewClient() {
    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
        WaterCodePrefs.validatedUrl(request.url.toString()) == null

    @Deprecated("For older WebViews")
    override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean =
        WaterCodePrefs.validatedUrl(url) == null
}

internal open class WaterChromeClient : WebChromeClient() {
    override fun onConsoleMessage(consoleMessage: ConsoleMessage): Boolean = true

    override fun onJsPrompt(
        view: WebView?,
        url: String?,
        message: String?,
        defaultValue: String?,
        result: android.webkit.JsPromptResult?,
    ): Boolean {
        result?.cancel()
        return true
    }
}

internal fun WebView.releaseWaterPage() {
    (parent as? ViewGroup)?.removeView(this)
    stopLoading()
    webChromeClient = null
    webViewClient = WebViewClient()
    destroy()
    CookieManager.getInstance().flush()
}
