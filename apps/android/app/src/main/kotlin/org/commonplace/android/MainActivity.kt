package org.commonplace.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import org.commonplace.android.ui.CommonplaceTheme
import org.commonplace.android.ui.NotesApp
import org.commonplace.android.ui.WritingScreen

class MainActivity : ComponentActivity() {
    private val session get() = (application as CommonplaceApp).session
    private val sync get() = (application as CommonplaceApp).sync
    private var host: WritingHost? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val blur = resources.getBoolean(R.bool.preview_blur) && !intent.getBooleanExtra("plainHeader", false)
        // The writing page is the real editor; the plain source box stays for the test build.
        val writing = if (BuildConfig.PAGE_EDITOR) {
            WritingHost(this, session, lifecycleScope).also { host = it }
        } else {
            null
        }
        setContent {
            CommonplaceTheme {
                if (writing != null) {
                    NotesApp(session, sync, blur) { snackbar -> WritingScreen(session, writing, snackbar) }
                } else {
                    NotesApp(session, sync, blur)
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        session.refresh()
    }

    override fun onStop() {
        // Turning the phone is not leaving: the sync goes on and the text waits.
        host?.save(background = true)
        if (!isChangingConfigurations) {
            sync.stop()
            session.stop()
        } else if (!session.syncing) {
            session.stop()
        }
        super.onStop()
    }

    override fun onDestroy() {
        host?.dispose()
        super.onDestroy()
    }
}
