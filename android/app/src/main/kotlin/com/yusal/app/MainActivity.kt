package com.yusal.app

import android.app.UiModeManager
import android.content.Intent
import android.content.res.Configuration
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var ready = false
    private val pending = mutableListOf<Map<String, Any>>()

    /// Until the first frame the window is all there is: it takes the
    /// page colour of the theme chosen in the app, not of the phone's.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        when (themeChoice()) {
            "night" -> window.setBackgroundDrawable(ColorDrawable(pageColor(true)))
            "day" -> window.setBackgroundDrawable(ColorDrawable(pageColor(false)))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yusal/theme").setMethodCallHandler { call, result ->
            if (call.method == "set") {
                setThemeChoice(call.arguments as? String ?: "auto")
                result.success(null)
            } else result.notImplemented()
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yusal/house_import")
        channel!!.setMethodCallHandler { call, result ->
            if (call.method == "getPending") {
                ready = true
                result.success(pending.toList())
                pending.clear()
            } else result.notImplemented()
        }
        receive(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receive(intent)
    }

    private fun themeChoice(): String =
        getSharedPreferences("yusal_theme", MODE_PRIVATE).getString("choice", "auto") ?: "auto"

    /// Remembers the app's theme choice (auto, day or night) for the next
    /// launch. From Android 12 the system draws the launch screen itself,
    /// before any code of the app runs: it follows the app's night mode,
    /// which is set here.
    private fun setThemeChoice(choice: String) {
        val prefs = getSharedPreferences("yusal_theme", MODE_PRIVATE)
        if (prefs.getString("choice", "auto") == choice) return
        prefs.edit().putString("choice", choice).apply()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(UiModeManager::class.java)?.setApplicationNightMode(
                when (choice) {
                    "night" -> UiModeManager.MODE_NIGHT_YES
                    "day" -> UiModeManager.MODE_NIGHT_NO
                    else -> UiModeManager.MODE_NIGHT_AUTO
                })
        }
    }

    /// The launch colour by day or at night (res/values*/colors.xml).
    private fun pageColor(night: Boolean): Int {
        val config = Configuration(resources.configuration)
        config.uiMode = (config.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
            (if (night) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO)
        return createConfigurationContext(config).getColor(R.color.launch_background)
    }

    private fun receive(intent: Intent?) {
        if (intent?.action != Intent.ACTION_VIEW) return
        val uri = intent.data ?: return
        Thread {
            val payload: Map<String, Any> = try {
                var size: Long? = null
                contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst() && !cursor.isNull(0)) size = cursor.getLong(0)
                }
                if (size != null && size!! > 10485760) {
                    mapOf("error" to "FILE_TOO_LARGE")
                } else {
                    contentResolver.openInputStream(uri)?.use { input ->
                        val output = ByteArrayOutputStream()
                        val chunk = ByteArray(8192)
                        var tooLarge = false
                        while (true) {
                            val count = input.read(chunk, 0, minOf(chunk.size, 10485761 - output.size()))
                            if (count <= 0) break
                            if (output.size() + count > 10485760) { tooLarge = true; break }
                            output.write(chunk, 0, count)
                        }
                        if (tooLarge) mapOf("error" to "FILE_TOO_LARGE") else mapOf("bytes" to output.toByteArray())
                    } ?: mapOf("error" to "IO_ERROR")
                }
            } catch (_: Exception) { mapOf("error" to "IO_ERROR") }
            runOnUiThread {
                if (ready) channel?.invokeMethod("importFile", payload) else pending.add(payload)
            }
        }.start()
    }
}
