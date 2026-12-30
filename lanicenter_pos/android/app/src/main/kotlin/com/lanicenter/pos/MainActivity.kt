package com.lanicenter.pos

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge

/** Till activity. This class does not start a Flutter engine. */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val catalog = PosShopDatabase.load(this)
        setContent {
            PosTillScreen(catalog)
        }
    }
}
