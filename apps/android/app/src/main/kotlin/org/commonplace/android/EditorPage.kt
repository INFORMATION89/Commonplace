package org.commonplace.android

import android.annotation.SuppressLint
import android.content.Context
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.core.net.toUri
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import org.json.JSONTokener
import kotlin.coroutines.resume

/** The only executable document in the writing area, served directly from the APK. */
internal class EditorPage(
    context: Context,
    private val onEvent: (EditorPage, JSONObject) -> Unit,
    private val onFailure: (EditorPage) -> Unit,
) {
    val view = WebView(context)
    private var live = true

    @SuppressLint("SetJavaScriptEnabled")
    fun start(): Boolean {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) return false
        view.settings.apply {
            javaScriptEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            blockNetworkLoads = true
        }
        view.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true

            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse {
                if (request.isForMainFrame && request.method == "GET" && request.url.toString() == document) {
                    val stream = runCatching { view.context.assets.open("index.html") }.getOrNull()
                    if (stream != null) return WebResourceResponse(
                        "text/html", "UTF-8", 200, "OK",
                        mapOf("Cache-Control" to "no-store", "X-Content-Type-Options" to "nosniff"),
                        stream,
                    )
                }
                return WebResourceResponse("text/plain", "UTF-8", 404, "Not found", emptyMap(), null)
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) failed()
            }

            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                failed()
                return true
            }
        }
        WebViewCompat.addWebMessageListener(view, "commonplaceAndroid", setOf(origin)) { sender, message, source, main, _ ->
            if (live && sender === view && main && source == origin.toUri() && view.url == document) {
                val data = message.data ?: return@addWebMessageListener
                val event = runCatching { JSONObject(data) }.getOrNull() ?: return@addWebMessageListener
                onEvent(this, event)
            }
        }
        view.loadUrl(document)
        return true
    }

    private fun failed() {
        if (!live) return
        live = false
        onFailure(this)
    }

    suspend fun call(name: String, args: JSONObject = JSONObject()): Any? = withTimeoutOrNull(replyTimeout) {
        if (!live || view.url != document) return@withTimeoutOrNull null
        suspendCancellableCoroutine { waiting ->
            val call = "window.commonplace?.call(${JSONObject.quote(name)}, JSON.parse(${JSONObject.quote(args.toString())}))"
            view.evaluateJavascript(call) { answer ->
                if (waiting.isActive) waiting.resume(
                    if (live) runCatching { JSONTokener(answer).nextValue() }.getOrNull() else null,
                )
            }
        }
    }

    fun dispose() {
        live = false
        (view.parent as? android.view.ViewGroup)?.removeView(view)
        view.destroy()
    }

    companion object {
        const val replyTimeout = 4_000L
        private const val origin = "https://editor.commonplace.invalid"
        private const val document = "$origin/index.html"
    }
}
