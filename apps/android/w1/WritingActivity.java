package org.commonplace.writing.preview;

import android.app.Activity;
import android.app.AlertDialog;
import android.view.ViewGroup;
import android.os.Bundle;
import android.view.WindowInsets;
import android.webkit.*;
import java.io.IOException;

// Isolated synthetic harness. No file chooser, JS bridge, network permission or note store.
public final class WritingActivity extends Activity {
    private static final String SAMPLE = "https://w1.invalid/index.html";
    private WebView editor;

    @Override public void onCreate(Bundle state) {
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            setTheme(android.R.style.Theme_DeviceDefault_DayNight);
        }
        super.onCreate(null);
        requestWindowFeature(android.view.Window.FEATURE_NO_TITLE);
        editor = new WebView(this);
        editor.setSaveEnabled(false);
        WebSettings settings = editor.getSettings();
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setBlockNetworkLoads(true);
        settings.setJavaScriptEnabled(true);
        editor.setWebViewClient(new WebViewClient() {
            @Override public boolean onRenderProcessGone(WebView view, RenderProcessGoneDetail detail) {
                // Android cannot reuse a WebView whose renderer has exited.
                // Never auto-reload and silently substitute the original sample.
                disposeEditor();
                if (!isFinishing() && !isDestroyed()) {
                    new AlertDialog.Builder(WritingActivity.this)
                        .setTitle("Writing preview stopped")
                        .setMessage("The practice note closed. Its edits were held in memory and cannot be recovered.")
                        .setPositiveButton("Restart sample", (dialog, which) -> recreate())
                        .setNegativeButton("Close", (dialog, which) -> finish())
                        .setOnCancelListener(dialog -> finish())
                        .show();
                }
                return true;
            }
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return true;
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                // Some WebViews intercept loadDataWithBaseURL's internal data URL too.
                // Serve only our exact main document. Never fall through to the network.
                if (request.isForMainFrame() && "GET".equals(request.getMethod())
                        && SAMPLE.equals(request.getUrl().toString())) {
                    try {
                        return new WebResourceResponse("text/html", "UTF-8", getAssets().open("index.html"));
                    } catch (IOException missing) {
                        // Fail closed, like every other request.
                    }
                }
                return new WebResourceResponse("text/plain", "UTF-8", null);
            }
        });
        android.widget.FrameLayout frame = new android.widget.FrameLayout(this);
        frame.addView(editor);
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            frame.setOnApplyWindowInsetsListener((v, insets) -> {
                android.graphics.Insets padding = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                v.setPadding(padding.left, padding.top, padding.right, padding.bottom);
                return WindowInsets.CONSUMED;
            });
        }
        setContentView(frame);
        editor.loadUrl(SAMPLE);
    }

    private void disposeEditor() {
        if (editor == null) return;
        ViewGroup parent = (ViewGroup) editor.getParent();
        if (parent != null) parent.removeView(editor);
        editor.destroy();
        editor = null;
    }

    @Override protected void onDestroy() {
        disposeEditor();
        super.onDestroy();
    }
}
