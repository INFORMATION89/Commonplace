package org.commonplace.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import org.commonplace.android.ui.CommonplaceTheme
import org.commonplace.android.ui.NotesApp

class MainActivity : ComponentActivity() {
    private val session get() = (application as CommonplaceApp).session
    private val sync get() = (application as CommonplaceApp).sync

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val blur = resources.getBoolean(R.bool.preview_blur) && !intent.getBooleanExtra("plainHeader", false)
        setContent { CommonplaceTheme { NotesApp(session, sync, blur) } }
    }

    override fun onStart() {
        super.onStart()
        session.refresh()
    }

    override fun onStop() {
        // Turning the phone is not leaving: the sync goes on and the text waits.
        if (!isChangingConfigurations) {
            sync.stop()
            session.stop()
        } else if (!session.syncing) {
            session.stop()
        }
        super.onStop()
    }
}
