package com.jassi.tyf_mobile

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val documentsExecutor = Executors.newSingleThreadExecutor()
    private var pendingDocument: DocumentRequest? = null

    private data class DocumentRequest(
        val result: MethodChannel.Result,
        val bytes: ByteArray?,
        val maxBytes: Int,
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tyf/backup_documents")
            .setMethodCallHandler { call, result ->
                if (call.method != "open" && call.method != "save") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingDocument != null) {
                    result.error("busy", "A file dialog is already open.", null)
                    return@setMethodCallHandler
                }
                val saving = call.method == "save"
                val bytes = if (saving) call.argument<ByteArray>("bytes") else null
                val limit = if (saving) bytes?.size else call.arguments as? Int
                if (limit == null || limit !in 1..(16 * 1024 * 1024)) {
                    result.error("size", "The backup exceeds the supported file size.", null)
                    return@setMethodCallHandler
                }
                val intent = Intent(
                    if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT
                ).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = if (saving) "application/octet-stream" else "*/*"
                    if (saving) putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                }
                pendingDocument = DocumentRequest(result, bytes, limit)
                try {
                    startActivityForResult(intent, BACKUP_DOCUMENT_REQUEST)
                } catch (error: Exception) {
                    pendingDocument = null
                    result.error("picker", "Could not open the file picker.", null)
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != BACKUP_DOCUMENT_REQUEST) return
        val request = pendingDocument ?: return
        pendingDocument = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            request.result.success(null)
            return
        }
        documentsExecutor.execute {
            try {
                val result = request.bytes?.let {
                    contentResolver.openOutputStream(uri, "wt")?.use { stream ->
                        stream.write(it)
                        stream.flush()
                    } ?: throw IOException("Could not open the selected destination.")
                    if (!readDocument(uri, it.size).contentEquals(it)) {
                        throw IOException("The saved file did not pass verification.")
                    }
                    true
                } ?: readDocument(uri, request.maxBytes)
                runOnUiThread { request.result.success(result) }
            } catch (error: Exception) {
                runOnUiThread {
                    request.result.error(
                        "file", "Could not read or verify the backup file.", null
                    )
                }
            }
        }
    }

    private fun readDocument(uri: Uri, limit: Int): ByteArray =
        contentResolver.openInputStream(uri)?.use { stream ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val count = stream.read(buffer)
                if (count < 0) break
                if (count > limit - output.size()) throw IOException("Backup file is too large.")
                output.write(buffer, 0, count)
            }
            output.toByteArray()
        } ?: throw IOException("Could not open the selected file.")

    override fun onDestroy() {
        documentsExecutor.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val BACKUP_DOCUMENT_REQUEST = 4801
    }
}
