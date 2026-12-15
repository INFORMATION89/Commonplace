package org.commonplace.writing.test;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Intent;
import android.os.Bundle;
import android.os.SystemClock;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.WebView;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.TimeUnit;

// Test APK only. Query the actual document without a production JS bridge,
// WebView debugging, dumping the accessibility tree or emitting note text.
public final class WritingTest extends Instrumentation {
    private static final long READY_MS = 60000;
    private static final String PACKAGE = "org.commonplace.writing.preview";
    private Activity activity;
    private String stage = "launch";

    @Override public void onCreate(Bundle arguments) {
        super.onCreate(arguments);
        start();
    }

    private WebView locate(View node) {
        if (node instanceof WebView) return (WebView)node;
        if (node instanceof ViewGroup) {
            ViewGroup group = (ViewGroup)node;
            for (int i = 0; i < group.getChildCount(); i++) {
                WebView found = locate(group.getChildAt(i));
                if (found != null) return found;
            }
        }
        return null;
    }

    private boolean evaluate(String expression) throws InterruptedException {
        ArrayBlockingQueue<String> reply = new ArrayBlockingQueue<>(1);
        runOnMainSync(() -> {
            WebView editor = locate(activity.findViewById(android.R.id.content));
            if (editor == null) reply.offer("gone");
            else editor.evaluateJavascript("Boolean(" + expression + ")", reply::offer);
        });
        String value = reply.poll(10, TimeUnit.SECONDS);
        if ("gone".equals(value)) throw new IllegalStateException("renderer lost");
        return "true".equals(value);
    }

    private void expect(String step, String predicate) throws InterruptedException {
        stage = step;
        long deadline = SystemClock.elapsedRealtime() + READY_MS;
        while (!evaluate(predicate)) {
            if (SystemClock.elapsedRealtime() >= deadline) throw new IllegalStateException("timeout");
            SystemClock.sleep(250);
        }
    }

    private void toggleSource() throws InterruptedException {
        stage = "document action";
        if (!evaluate("(document.querySelector('#options').click(), " +
                "document.querySelector('#source').click(), true)")) {
            throw new IllegalStateException("source action failed");
        }
    }

    @Override public void onStart() {
        Bundle report = new Bundle();
        int code = Activity.RESULT_CANCELED;
        try {
            activity = startActivitySync(new Intent().setClassName(PACKAGE, PACKAGE + ".WritingActivity")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK));
            String visual = "document.querySelector('.cm-content[contenteditable=true] .strong')" +
                "?.innerText === 'thin line of white'";
            expect("visible emphasis", visual + " && document.querySelector('.strong').offsetHeight > 0");
            toggleSource();
            expect("source markers", "document.querySelector('#editor.raw .cm-content')" +
                "?.innerText.includes('**thin line of white**')");
            toggleSource();
            expect("return to visual", visual);
            // Back closes an open search panel first and leaves the note open.
            stage = "open search";
            evaluate("(document.querySelector('#findopen').click(), true)");
            expect("search open", "!document.querySelector('#find').hidden");
            stage = "back closes search";
            sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK);
            expect("search closed by Back", "document.querySelector('#find').hidden");
            expect("note still open", visual);
            code = Activity.RESULT_OK;
            report.putString("w1", "passed");
        } catch (Exception error) {
            report.putString("w1", "failed at " + stage + " (" + error.getClass().getSimpleName() + ")");
        } finally {
            finish(code, report);
        }
    }
}
