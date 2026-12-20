package org.commonplace.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import org.commonplace.android.ui.CommonplaceTheme
import org.commonplace.android.ui.NotesApp
import org.commonplace.android.ui.WritingScreen

/** The writing preview: the real library and the shared editor page. */
class WritingActivity : ComponentActivity() {
    private val session get() = (application as CommonplaceApp).session
    private val sync get() = (application as CommonplaceApp).sync
    private lateinit var host: WritingHost

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        host = WritingHost(this, session, lifecycleScope)
        setContent {
            CommonplaceTheme {
                NotesApp(session, sync, blur = true) { snackbar -> WritingScreen(session, host, snackbar) }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        if (session.open == null) session.refresh()
    }

    override fun onStop() {
        host.save(background = true)
        super.onStop()
    }

    override fun onDestroy() {
        host.dispose()
        super.onDestroy()
    }
}
