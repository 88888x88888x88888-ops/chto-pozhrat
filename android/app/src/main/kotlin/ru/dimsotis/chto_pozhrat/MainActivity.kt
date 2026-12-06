package ru.dimsotis.chto_pozhrat

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channel = "ru.dimsotis.chto_pozhrat/platform"
    private val reqPickImage = 4107
    private var pendingPickResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getFilesDir" -> result.success(filesDir.absolutePath)
                    "readClipboardImage" -> result.success(readClipboardImage())
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (!url.isNullOrBlank()) {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            startActivity(intent)
                        }
                        result.success(true)
                    }
                    "pickImage" -> {
                        pendingPickResult?.success(null)
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "image/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, reqPickImage)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun readClipboardImage(): String? {
        return try {
            val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return null
            val clip = cm.primaryClip ?: return null
            if (clip.itemCount == 0) return null
            val uri = clip.getItemAt(0).uri ?: return null
            val mime = contentResolver.getType(uri) ?: ""
            if (!mime.startsWith("image/")) return null
            val ext = when {
                mime.contains("png") -> ".png"
                mime.contains("webp") -> ".webp"
                else -> ".jpg"
            }
            val photosDir = File(filesDir, "photos").apply { mkdirs() }
            val dest = File(photosDir, "clip_${System.currentTimeMillis()}$ext")
            contentResolver.openInputStream(uri)?.use { input ->
                dest.outputStream().use { output -> input.copyTo(output) }
            }
            if (dest.exists() && dest.length() > 0) dest.absolutePath else null
        } catch (_: Exception) {
            null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == reqPickImage) {
            val cb = pendingPickResult
            pendingPickResult = null
            if (cb == null) return
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                cb.success(null)
                return
            }
            try {
                val photosDir = File(filesDir, "photos").apply { mkdirs() }
                val dest = File(photosDir, "dish_${System.currentTimeMillis()}.jpg")
                contentResolver.openInputStream(uri)?.use { input ->
                    dest.outputStream().use { output -> input.copyTo(output) }
                }
                cb.success(dest.absolutePath)
            } catch (_: Exception) {
                cb.success(null)
            }
        }
    }
}
