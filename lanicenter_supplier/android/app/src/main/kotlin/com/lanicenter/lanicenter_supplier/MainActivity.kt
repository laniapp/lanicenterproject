package com.lanicenter.supplier

import android.graphics.Bitmap
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext

object LaniCamera {
    private var launchPreview: (() -> Unit)? = null
    var onBitmap: ((Bitmap?) -> Unit)? = null

    fun bind(activity: ComponentActivity) {
        val launcher = activity.registerForActivityResult(ActivityResultContracts.TakePicturePreview()) { bitmap ->
            onBitmap?.invoke(bitmap)
            onBitmap = null
        }
        launchPreview = { launcher.launch(null) }
    }

    fun take(onResult: (Bitmap?) -> Unit) {
        onBitmap = onResult
        launchPreview?.invoke()
    }
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        LaniCamera.bind(this)
        setContent {
            val context = LocalContext.current
            val model = remember { LaniSupplierModel(context.applicationContext) }
            LaniSupplierRoot(model)
        }
    }
}
