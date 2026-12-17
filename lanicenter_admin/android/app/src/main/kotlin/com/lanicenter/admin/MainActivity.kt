package com.lanicenter.admin

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent

/** OPS inbox. This activity does not start a Flutter engine. */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        rememberLaunchBearer(intent)
        setContent {
            OpsInboxApp()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        rememberLaunchBearer(intent)
    }

    private fun rememberLaunchBearer(intent: Intent?) {
        val token = intent?.getStringExtra("lani_qa_token")?.trim().orEmpty()
        if (token.isEmpty()) return
        OpsSession.rememberLaunch(token)
        intent?.removeExtra("lani_qa_token")
    }
}
