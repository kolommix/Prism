package com.kolommix.prism

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.TextView
import com.google.zxing.BarcodeFormat
import com.journeyapps.barcodescanner.BarcodeView
import com.journeyapps.barcodescanner.CameraPreview
import com.journeyapps.barcodescanner.DefaultDecoderFactory
import com.journeyapps.barcodescanner.ViewfinderView

/** Private camera preview. Decode one QR in memory and give only its text to Dart. */
class DeviceQrActivity : Activity() {
    private lateinit var scanner: BarcodeView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The camera is looking at a one-time credential. Keep it out of Recents.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        scanner = BarcodeView(this).apply {
            decoderFactory = DefaultDecoderFactory(listOf(BarcodeFormat.QR_CODE))
            addStateListener(object : CameraPreview.StateListener {
                override fun cameraError(error: Exception) = unavailable()
                override fun previewSized() {}
                override fun previewStarted() {}
                override fun previewStopped() {}
                override fun cameraClosed() {}
            })
        }
        val finder = ViewfinderView(this, null).apply {
            setCameraPreview(scanner)
            setLaserVisibility(false)
        }
        val pad = (resources.displayMetrics.density * 16).toInt()
        val prompt = TextView(this).apply {
            text = intent.getStringExtra("prompt")
            textSize = 17f
            gravity = Gravity.CENTER
            setPadding(pad, pad, pad, pad)
            setTextColor(Color.WHITE)
            setBackgroundColor(0xCC101010.toInt())
        }
        val cancel = Button(this).apply {
            text = intent.getStringExtra("cancel") ?: getString(android.R.string.cancel)
            isAllCaps = false
            setOnClickListener { finish() }
        }
        setContentView(FrameLayout(this).apply {
            fitsSystemWindows = true
            addView(scanner, MATCH_PARENT, MATCH_PARENT)
            addView(finder, MATCH_PARENT, MATCH_PARENT)
            addView(prompt, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.TOP))
            val bottom = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            addView(cancel, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, bottom).apply {
                bottomMargin = pad
            })
        })
    }

    override fun onResume() {
        super.onResume()
        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            unavailable()
            return
        }
        scanner.resume()
        scanner.decodeSingle { result ->
            if (!isFinishing) {
                setResult(RESULT_OK, Intent().putExtra("qr", result.text))
                finish()
            }
        }
    }

    override fun onPause() {
        scanner.stopDecoding()
        scanner.pause()
        super.onPause()
    }

    private fun unavailable() {
        if (isFinishing) return
        setResult(RESULT_FIRST_USER)
        finish()
    }
}
