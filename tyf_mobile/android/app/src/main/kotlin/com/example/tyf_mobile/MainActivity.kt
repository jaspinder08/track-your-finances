package com.jassi.tyf_mobile

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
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
        val isTreePicker: Boolean = false,
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tyf/backup_documents")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open", "save" -> handleDocumentFileCall(call.method, call.arguments, call.argument<ByteArray>("bytes"), call.argument<String>("name"), result)
                    "pickDirectory" -> handlePickDirectory(result)
                    "hasDirectoryAccess" -> handleHasDirectoryAccess(call.argument<String>("uri"), result)
                    "listDirectoryBackups" -> handleListDirectoryBackups(call.argument<String>("uri"), result)
                    "saveToDirectory" -> handleSaveToDirectory(
                        call.argument<String>("treeUri"),
                        call.argument<String>("name"),
                        call.argument<ByteArray>("bytes"),
                        result,
                    )
                    "readDocumentUri" -> handleReadDocumentUri(
                        call.argument<String>("uri"),
                        call.argument<Int>("maxBytes"),
                        result,
                    )
                    "deleteDocumentUri" -> handleDeleteDocumentUri(
                        call.argument<String>("uri"),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleDocumentFileCall(
        method: String,
        rawArgs: Any?,
        bytesArg: ByteArray?,
        nameArg: String?,
        result: MethodChannel.Result,
    ) {
        if (pendingDocument != null) {
            result.error("busy", "A file dialog is already open.", null)
            return
        }
        val saving = method == "save"
        val bytes = if (saving) bytesArg else null
        val limit = if (saving) bytes?.size else rawArgs as? Int
        if (limit == null || limit !in 1..(16 * 1024 * 1024)) {
            result.error("size", "The backup exceeds the supported file size.", null)
            return
        }
        val intent = Intent(
            if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT
        ).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = if (saving) "application/octet-stream" else "*/*"
            if (saving) putExtra(Intent.EXTRA_TITLE, nameArg)
        }
        pendingDocument = DocumentRequest(result, bytes, limit)
        try {
            startActivityForResult(intent, BACKUP_DOCUMENT_REQUEST)
        } catch (error: Exception) {
            pendingDocument = null
            result.error("picker", "Could not open the file picker.", null)
        }
    }

    private fun handlePickDirectory(result: MethodChannel.Result) {
        if (pendingDocument != null) {
            result.error("busy", "A file dialog is already open.", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
        }
        pendingDocument = DocumentRequest(result, null, 0, isTreePicker = true)
        try {
            startActivityForResult(intent, BACKUP_DIRECTORY_REQUEST)
        } catch (error: Exception) {
            pendingDocument = null
            result.error("picker", "Could not open the folder picker.", null)
        }
    }

    private fun handleHasDirectoryAccess(treeUriString: String?, result: MethodChannel.Result) {
        if (treeUriString.isNullOrBlank()) {
            result.success(false)
            return
        }
        val target = Uri.parse(treeUriString)
        val persisted = contentResolver.persistedUriPermissions.any {
            it.uri == target && it.isReadPermission && it.isWritePermission
        }
        result.success(persisted)
    }

    private fun handleListDirectoryBackups(treeUriString: String?, result: MethodChannel.Result) {
        if (treeUriString.isNullOrBlank()) {
            result.error("arg", "Missing directory URI.", null)
            return
        }
        documentsExecutor.execute {
            try {
                val treeUri = Uri.parse(treeUriString)
                val docId = DocumentsContract.getTreeDocumentId(treeUri)
                val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)
                val items = mutableListOf<Map<String, Any>>()
                val projection = arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_SIZE,
                    DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                )
                contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                    val nameCol = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                    val sizeCol = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_SIZE)
                    val modCol = cursor.getColumnIndexOrThrow(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
                    while (cursor.moveToNext()) {
                        val name = cursor.getString(nameCol) ?: continue
                        if (!name.endsWith(".tyfbackup")) continue
                        val childId = cursor.getString(idCol) ?: continue
                        val childUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, childId)
                        val size = if (cursor.isNull(sizeCol)) 0L else cursor.getLong(sizeCol)
                        val mod = if (cursor.isNull(modCol)) 0L else cursor.getLong(modCol)
                        items.add(
                            mapOf(
                                "uri" to childUri.toString(),
                                "name" to name,
                                "sizeBytes" to size,
                                "lastModifiedMs" to mod,
                            )
                        )
                    }
                }
                runOnUiThread { result.success(items) }
            } catch (error: SecurityException) {
                runOnUiThread { result.error("permission", "Directory permission was revoked.", null) }
            } catch (error: Exception) {
                runOnUiThread { result.error("file", "Could not list backups in folder.", null) }
            }
        }
    }

    private fun handleSaveToDirectory(
        treeUriString: String?,
        name: String?,
        bytes: ByteArray?,
        result: MethodChannel.Result,
    ) {
        if (treeUriString.isNullOrBlank() || name.isNullOrBlank() || bytes == null || bytes.size !in 1..(16 * 1024 * 1024)) {
            result.error("arg", "Invalid external backup parameters.", null)
            return
        }
        documentsExecutor.execute {
            try {
                val treeUri = Uri.parse(treeUriString)
                val parentDocId = DocumentsContract.getTreeDocumentId(treeUri)
                val parentDocUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, parentDocId)
                val createdUri = DocumentsContract.createDocument(
                    contentResolver,
                    parentDocUri,
                    "application/octet-stream",
                    name,
                ) ?: throw IOException("Could not create backup file in folder.")

                contentResolver.openOutputStream(createdUri, "wt")?.use { stream ->
                    stream.write(bytes)
                    stream.flush()
                } ?: throw IOException("Could not write backup file.")

                if (!readDocument(createdUri, bytes.size).contentEquals(bytes)) {
                    try {
                        DocumentsContract.deleteDocument(contentResolver, createdUri)
                    } catch (_: Exception) {}
                    throw IOException("Saved external backup failed verification.")
                }
                runOnUiThread { result.success(createdUri.toString()) }
            } catch (error: SecurityException) {
                runOnUiThread { result.error("permission", "External folder permission was revoked.", null) }
            } catch (error: Exception) {
                runOnUiThread { result.error("file", error.message ?: "Could not save external backup.", null) }
            }
        }
    }

    private fun handleReadDocumentUri(uriString: String?, maxBytes: Int?, result: MethodChannel.Result) {
        val limit = maxBytes ?: (16 * 1024 * 1024)
        if (uriString.isNullOrBlank() || limit !in 1..(16 * 1024 * 1024)) {
            result.error("arg", "Invalid backup file URI.", null)
            return
        }
        documentsExecutor.execute {
            try {
                val bytes = readDocument(Uri.parse(uriString), limit)
                runOnUiThread { result.success(bytes) }
            } catch (error: SecurityException) {
                runOnUiThread { result.error("permission", "Backup permission was revoked.", null) }
            } catch (error: Exception) {
                runOnUiThread { result.error("file", "Could not read backup file.", null) }
            }
        }
    }

    private fun handleDeleteDocumentUri(uriString: String?, result: MethodChannel.Result) {
        if (uriString.isNullOrBlank()) {
            result.error("arg", "Missing backup file URI.", null)
            return
        }
        documentsExecutor.execute {
            try {
                val deleted = DocumentsContract.deleteDocument(contentResolver, Uri.parse(uriString))
                runOnUiThread { result.success(deleted) }
            } catch (error: Exception) {
                runOnUiThread { result.error("file", "Could not delete backup file.", null) }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != BACKUP_DOCUMENT_REQUEST && requestCode != BACKUP_DIRECTORY_REQUEST) return
        val request = pendingDocument ?: return
        pendingDocument = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            request.result.success(null)
            return
        }
        if (request.isTreePicker) {
            try {
                val takeFlags = (data.flags and
                    (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION))
                    .let { if (it == 0) (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION) else it }
                contentResolver.takePersistableUriPermission(uri, takeFlags)
                val docId = DocumentsContract.getTreeDocumentId(uri)
                val displayName = docId.substringAfterLast(':').ifBlank { docId }
                request.result.success(
                    mapOf(
                        "uri" to uri.toString(),
                        "displayName" to displayName,
                    )
                )
            } catch (error: Exception) {
                request.result.error("permission", "Could not persist folder access.", null)
            }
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
        const val BACKUP_DIRECTORY_REQUEST = 4802
    }
}
