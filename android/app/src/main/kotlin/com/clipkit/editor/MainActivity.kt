package com.clipkit.editor

import android.content.ContentUris
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "clipcraft/gallery")
            .setMethodCallHandler { call, result ->
                if (call.method != "openVideo") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uri = findSavedVideo(call.argument<String>("name"))
                if (uri == null) {
                    result.error("NOT_FOUND", "Saved video not found in gallery", null)
                    return@setMethodCallHandler
                }
                val intent = Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "video/mp4")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                try {
                    startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("NO_VIEWER", e.message, null)
                }
            }
    }

    /// Finds the saved export by its file name, falling back to the newest
    /// video in the ClipCraft album when the name was changed on save.
    private fun findSavedVideo(name: String?): Uri? {
        val collection = MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        val projection = arrayOf(MediaStore.Video.Media._ID)
        val newest = "${MediaStore.Video.Media.DATE_ADDED} DESC"

        if (name != null) {
            contentResolver.query(
                collection,
                projection,
                "${MediaStore.Video.Media.DISPLAY_NAME} = ?",
                arrayOf(name),
                newest,
            )?.use { cursor ->
                if (cursor.moveToFirst()) return idToUri(collection, cursor.getLong(0))
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            contentResolver.query(
                collection,
                projection,
                "${MediaStore.Video.Media.RELATIVE_PATH} LIKE ?",
                arrayOf("Movies/ClipCraft%"),
                newest,
            )?.use { cursor ->
                if (cursor.moveToFirst()) return idToUri(collection, cursor.getLong(0))
            }
        }
        return null
    }

    private fun idToUri(collection: Uri, id: Long): Uri =
        ContentUris.withAppendedId(collection, id)
}
