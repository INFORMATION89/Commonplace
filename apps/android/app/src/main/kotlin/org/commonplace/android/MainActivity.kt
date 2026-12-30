package org.commonplace.android

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.launch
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
        // A rotation, or reopening from Recents, hands over the same share again: it is saved once.
        if (savedInstanceState == null && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) take(intent)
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

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        take(intent)
    }

    private fun take(intent: Intent) {
        val shared = sharedNote(intent) ?: return
        session.shareIn(shared) { id ->
            lifecycleScope.launch {
                // The open note is saved and left first. If that fails it stays, and the new note is in the list.
                host?.back()?.join()
                session.openNote(id)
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
