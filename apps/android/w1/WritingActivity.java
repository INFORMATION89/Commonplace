package org.commonplace.writing.preview;

import android.app.Activity;
import android.os.Bundle;
import android.view.WindowInsets;
import android.webkit.*;
import java.io.*;
import java.nio.charset.StandardCharsets;

// Isolated synthetic harness. No file chooser, JS bridge, network permission or note store.
public final class WritingActivity extends Activity {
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
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return true;
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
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
        try (Reader input = new InputStreamReader(getAssets().open("index.html"), StandardCharsets.UTF_8)) {
            StringBuilder html = new StringBuilder();
            char[] buffer = new char[8192];
            int count;
            while ((count = input.read(buffer)) != -1) html.append(buffer, 0, count);
            editor.loadDataWithBaseURL("https://w1.invalid/", html.toString(), "text/html", "UTF-8", null);
        } catch (IOException error) {
            throw new IllegalStateException("Missing W1 sample", error);
        }
    }

    @Override protected void onDestroy() {
        ((android.view.ViewGroup)editor.getParent()).removeView(editor);
        editor.destroy();
        super.onDestroy();
    }
}
