package org.commonplace.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import org.commonplace.android.ui.CommonplaceTheme
import org.commonplace.android.ui.NotesApp

class MainActivity : ComponentActivity() {
    private val session get() = (application as CommonplaceApp).session

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent { CommonplaceTheme { NotesApp(session) } }
    }

    override fun onStart() {
        super.onStart()
        session.refresh()
    }

    override fun onStop() {
        session.stop()
        super.onStop()
    }
}
