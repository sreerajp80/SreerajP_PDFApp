package `in`.sreerajp.pdfapp

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.system.Os
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Bridges scoped-storage file opening to Flutter (Phase 1).
 *
 * The app never browses storage. Files come in only through:
 *  - the system picker (`ACTION_OPEN_DOCUMENT`, method `pickPdf`), always sent to the
 *    built-in picker (see [routeToSystemPicker]), and
 *  - "Open with" / share intents (`ACTION_VIEW` / `ACTION_SEND`), streamed on
 *    the [openEventChannel].
 *
 * Because pdfium needs random access and cannot read a `content://` URI, the
 * picked content is copied into the app's private cache and the cache path is
 * returned. The original is only ever read (copy-on-read). For the picker we
 * take a *persistable* URI permission so the recents list can reopen the file
 * later; the durable identity stored by Dart is the URI, not the cache path.
 */
class MainActivity : FlutterActivity() {

    private val methodChannelName = "in.sreerajp.pdfapp/open"
    private val eventChannelName = "in.sreerajp.pdfapp/open_events"
    private val screenChannelName = "in.sreerajp.pdfapp/screen"

    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickMulti: MethodChannel.Result? = null
    private var pendingPickCert: MethodChannel.Result? = null
    private var pendingPickImage: MethodChannel.Result? = null
    private var pendingSave: MethodChannel.Result? = null
    private var pendingSaveSource: String? = null
    private var pendingPickFolder: MethodChannel.Result? = null
    private var eventSink: EventChannel.EventSink? = null

    // PDF data bridge (Phase 2). Owns its own channel; see PdfBoxHandler.
    private var pdfBoxHandler: PdfBoxHandler? = null

    // Signature verification (Phase 7). Owns its own channel; see SignatureHandler.
    private var signatureHandler: SignatureHandler? = null

    // An "Open with" intent that arrived before Dart was listening.
    private var initialIntentPayload: Map<String, Any?>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Keeps the screen on while the reader auto-scrolls. Only a window flag:
        // no permission, and it ends with the window.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, screenChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "keepScreenOn" -> {
                        if (call.argument<Boolean>("on") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickPdf" -> startPickPdf(call.argument<String>("initialUri"), result)
                    "pickPdfs" -> startPickPdfs(result)
                    "pickCertificate" -> startPickCertificate(result)
                    "pickImage" -> startPickImage(result)
                    "saveToDevice" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val suggestedName = call.argument<String>("suggestedName")
                        val mimeType = call.argument<String>("mimeType") ?: "application/pdf"
                        if (sourcePath.isNullOrEmpty() || suggestedName.isNullOrEmpty()) {
                            result.error("bad_args", "Missing sourcePath or suggestedName.", null)
                        } else {
                            startSaveToDevice(sourcePath, suggestedName, mimeType, result)
                        }
                    }
                    "resolveToCache" -> {
                        val uri = call.argument<String>("uri")
                        if (uri == null) {
                            result.error("bad_args", "Missing uri.", null)
                        } else {
                            resolveToCache(uri, result)
                        }
                    }
                    "hasLastingAccess" -> {
                        val uri = call.argument<String>("uri")
                        if (uri == null) {
                            result.error("bad_args", "Missing uri.", null)
                        } else {
                            result.success(hasLastingAccess(Uri.parse(uri)))
                        }
                    }
                    "releaseAllAccess" -> result.success(releaseAllAccess())
                    // Device sync: the folder received PDFs are saved into.
                    "pickFolder" -> startPickFolder(result)
                    "folderStatus" -> {
                        val tree = call.argument<String>("uri")?.let { Uri.parse(it) }
                        if (tree == null || !FolderSaver.hasAccess(contentResolver, tree)) {
                            result.success(null)
                        } else {
                            result.success(FolderSaver.folderName(contentResolver, tree))
                        }
                    }
                    "releaseFolder" -> {
                        call.argument<String>("uri")?.let {
                            FolderSaver.releaseAccess(contentResolver, Uri.parse(it))
                        }
                        result.success(null)
                    }
                    "saveFilesToFolder" -> {
                        val tree = call.argument<String>("uri")
                        val files = call.argument<List<Map<String, String>>>("files")
                        if (tree == null || files == null) {
                            result.error("bad_args", "Missing folder or files.", null)
                        } else {
                            saveFilesToFolder(Uri.parse(tree), files, result)
                        }
                    }
                    "getInitialIntent" -> result.success(consumeInitialIntent())
                    "shareFiles" -> {
                        val paths = call.argument<List<String>>("paths")
                        val mimeType = call.argument<String>("mimeType")
                        val title = call.argument<String>("title")
                        if (paths.isNullOrEmpty()) {
                            result.error("bad_args", "Missing paths.", null)
                        } else {
                            shareFiles(paths, mimeType, title, result)
                        }
                    }
                    "shareText" -> {
                        val text = call.argument<String>("text")
                        if (text == null) {
                            result.error("bad_args", "Missing text.", null)
                        } else {
                            shareText(text, result)
                        }
                    }
                    "openAppSettings" -> {
                        try {
                            val intent = Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.fromParts("package", packageName, null)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("settings_failed", "Could not open system app settings.", e.message)
                        }
                    }
                    "openPrintSettings" -> {
                        try {
                            val intent = Intent(android.provider.Settings.ACTION_PRINT_SETTINGS).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            try {
                                val intent = Intent(android.provider.Settings.ACTION_SETTINGS).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                                result.success(null)
                            } catch (e2: Exception) {
                                result.error("settings_failed", "Could not open print settings.", e2.message)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                    eventSink = sink
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        pdfBoxHandler = PdfBoxHandler(this, flutterEngine.dartExecutor.binaryMessenger)
        signatureHandler = SignatureHandler(this, flutterEngine.dartExecutor.binaryMessenger)
        TtsHandler(this, flutterEngine.dartExecutor.binaryMessenger)
        PrintHandler(this, flutterEngine.dartExecutor.binaryMessenger)

        // Capture a launch "Open with" intent so Dart can ask for it once ready.
        initialIntentPayload = payloadFromIntent(intent)
    }

    override fun onDestroy() {
        pdfBoxHandler?.dispose()
        pdfBoxHandler = null
        signatureHandler?.dispose()
        signatureHandler = null
        super.onDestroy()
    }

    // --- System picker (ACTION_OPEN_DOCUMENT) ---

    /**
     * Finds the phone's built-in system picker for [intent], or `null` if there is none.
     *
     * Another installed app can say it handles "open a document" and be set as the
     * default. Such an app may hand back only short-lived access, so recent files later
     * fail to reopen. The built-in picker (DocumentsUI) gives lasting access, so we go to
     * it directly. A package ending in `.documentsui` is preferred by name, because some
     * phones also ship their own file manager as a system app that answers the request.
     */
    private fun systemPickerPackage(intent: Intent): String? {
        val handlers = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.queryIntentActivities(
                    intent,
                    PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
            }
        } catch (_: Exception) {
            return null
        }
        val systemApps = handlers.mapNotNull { info ->
            val app = info.activityInfo?.applicationInfo ?: return@mapNotNull null
            if (app.flags and ApplicationInfo.FLAG_SYSTEM != 0) app.packageName else null
        }
        return systemApps.firstOrNull { it.endsWith(".documentsui") } ?: systemApps.firstOrNull()
    }

    /**
     * Sends [intent] straight to the system picker when one is found. When none is
     * found, the intent is left as it is, so the picker still opens (never a dead button).
     */
    private fun routeToSystemPicker(intent: Intent) {
        systemPickerPackage(intent)?.let { intent.setPackage(it) }
    }

    /**
     * [initialUri], when given, asks the picker to start in that file's folder (used to
     * find a recent file again). The picker may ignore it; that is fine.
     */
    private fun startPickPdf(initialUri: String?, result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "A pick is already in progress.", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/pdf"
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
            if (initialUri != null) {
                try {
                    putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(initialUri))
                } catch (_: Exception) {
                    // A bad hint must never stop the picker from opening.
                }
            }
        }
        try {
            routeToSystemPicker(intent)
            startActivityForResult(intent, REQUEST_PICK_PDF)
        } catch (e: Exception) {
            pendingPick = null
            result.error("no_picker", "No file picker is available.", e.message)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQUEST_PICK_PDF -> handlePickResult(resultCode, data)
            REQUEST_PICK_PDFS -> handlePickMultiResult(resultCode, data)
            REQUEST_SAVE_DOC -> handleSaveResult(resultCode, data)
            REQUEST_PICK_CERT -> handlePickCertResult(resultCode, data)
            REQUEST_PICK_IMAGE -> handlePickImageResult(resultCode, data)
            REQUEST_PICK_FOLDER -> handlePickFolderResult(resultCode, data)
        }
    }

    // --- Device sync: receive folder (ACTION_OPEN_DOCUMENT_TREE) ---

    private fun startPickFolder(result: MethodChannel.Result) {
        if (pendingPickFolder != null) {
            result.error("busy", "A folder pick is already in progress.", null)
            return
        }
        pendingPickFolder = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        }
        try {
            routeToSystemPicker(intent)
            startActivityForResult(intent, REQUEST_PICK_FOLDER)
        } catch (e: Exception) {
            pendingPickFolder = null
            result.error("no_picker", "No folder picker is available.", e.message)
        }
    }

    private fun handlePickFolderResult(resultCode: Int, data: Intent?) {
        val result = pendingPickFolder ?: return
        pendingPickFolder = null
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) {
            result.success(null) // user cancelled
            return
        }
        try {
            FolderSaver.keepAccess(contentResolver, tree)
            result.success(
                mapOf(
                    "uri" to tree.toString(),
                    "name" to (FolderSaver.folderName(contentResolver, tree) ?: ""),
                ),
            )
        } catch (e: Exception) {
            result.error("no_access", "Could not keep access to the folder.", e.message)
        }
    }

    /** Copies on a background thread: large PDFs must never block the UI. */
    private fun saveFilesToFolder(
        tree: Uri,
        files: List<Map<String, String>>,
        result: MethodChannel.Result,
    ) {
        Thread {
            try {
                val saved = FolderSaver.saveAll(contentResolver, tree, files)
                runOnUiThread { result.success(saved) }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("save_failed", "Could not save into the folder.", e.message)
                }
            }
        }.start()
    }

    private fun handlePickResult(resultCode: Int, data: Intent?) {
        val result = pendingPick ?: return
        pendingPick = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null) // user cancelled
            return
        }
        val uri = data.data!!
        // Persist read access so recents can reopen after a reboot.
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (_: SecurityException) {
            // Some providers don't grant persistable access; recents may fail
            // to reopen later, which Dart handles gracefully.
        }
        deliverCopy(uri, result)
    }

    private fun handlePickMultiResult(resultCode: Int, data: Intent?) {
        val result = pendingPickMulti ?: return
        pendingPickMulti = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(emptyList<Map<String, Any?>>()) // user cancelled
            return
        }
        // Gather one or many picked items (clipData for multi-select, data for single).
        val uris = arrayListOf<Uri>()
        val clip = data.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i).uri?.let { uris.add(it) }
            }
        } else {
            data.data?.let { uris.add(it) }
        }
        try {
            result.success(uris.map { pdfPayload(it) })
        } catch (e: Exception) {
            result.error("copy_failed", "Could not read a selected file.", e.message)
        }
    }

    private fun handleSaveResult(resultCode: Int, data: Intent?) {
        val result = pendingSave ?: return
        val sourcePath = pendingSaveSource
        pendingSave = null
        pendingSaveSource = null

        if (resultCode != Activity.RESULT_OK || data?.data == null || sourcePath == null) {
            result.success(null) // user cancelled
            return
        }
        val target = data.data!!
        try {
            val source = File(sourcePath)
            if (!source.exists()) {
                result.error("file_not_found", "The file to save is gone.", null)
                return
            }
            contentResolver.openOutputStream(target).use { output ->
                requireNotNull(output) { "Could not open the chosen location." }
                source.inputStream().use { input -> input.copyTo(output) }
            }
            result.success(queryDisplayName(target) ?: source.name)
        } catch (e: Exception) {
            result.error("save_failed", "Could not save the file.", e.message)
        }
    }

    // --- Multi-select picker for merge (ACTION_OPEN_DOCUMENT + ALLOW_MULTIPLE) ---

    private fun startPickPdfs(result: MethodChannel.Result) {
        if (pendingPickMulti != null) {
            result.error("busy", "A pick is already in progress.", null)
            return
        }
        pendingPickMulti = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/pdf"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            routeToSystemPicker(intent)
            startActivityForResult(intent, REQUEST_PICK_PDFS)
        } catch (e: Exception) {
            pendingPickMulti = null
            result.error("no_picker", "No file picker is available.", e.message)
        }
    }

    // --- Certificate picker for the trust store (Phase 7) ---

    /**
     * Picks a certificate file and copies it into the cache, returning the path.
     *
     * No *persistable* permission is taken here, unlike [startPickPdf]: the file is read once
     * and its bytes go into the trust store, so there is nothing to reopen later and no reason
     * to hold lasting access to the user's storage.
     *
     * The type filter is a convenience, not a check — the picker cannot be trusted to return
     * what it advertises, so the file is still parsed as untrusted input on the other side.
     */
    private fun startPickCertificate(result: MethodChannel.Result) {
        if (pendingPickCert != null) {
            result.error("busy", "A pick is already in progress.", null)
            return
        }
        pendingPickCert = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, CERT_MIME_TYPES)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            routeToSystemPicker(intent)
            startActivityForResult(intent, REQUEST_PICK_CERT)
        } catch (e: Exception) {
            pendingPickCert = null
            result.error("no_picker", "No file picker is available.", e.message)
        }
    }

    // --- Signature picture picker (ACTION_OPEN_DOCUMENT, images only) ---

    /**
     * Lets the user pick a picture of their signature. Read-only, one-time access: the bytes
     * are copied to the cache once, so no lasting permission is taken. The type filter is a
     * convenience, not a check — the Dart side decodes the copy as untrusted input.
     */
    private fun startPickImage(result: MethodChannel.Result) {
        if (pendingPickImage != null) {
            result.error("busy", "A pick is already in progress.", null)
            return
        }
        pendingPickImage = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
            putExtra(Intent.EXTRA_MIME_TYPES, IMAGE_MIME_TYPES)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            routeToSystemPicker(intent)
            startActivityForResult(intent, REQUEST_PICK_IMAGE)
        } catch (e: Exception) {
            pendingPickImage = null
            result.error("no_picker", "No file picker is available.", e.message)
        }
    }

    private fun handlePickImageResult(resultCode: Int, data: Intent?) {
        val result = pendingPickImage ?: return
        pendingPickImage = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null) // user cancelled
            return
        }
        try {
            val uri = data.data!!
            val name = queryDisplayName(uri) ?: "signature"
            result.success(copyToCache(uri, name).absolutePath)
        } catch (e: Exception) {
            result.error("copy_failed", "Could not read the selected file.", e.message)
        }
    }

    private fun handlePickCertResult(resultCode: Int, data: Intent?) {
        val result = pendingPickCert ?: return
        pendingPickCert = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null) // user cancelled
            return
        }
        try {
            val uri = data.data!!
            val name = queryDisplayName(uri) ?: "certificate"
            result.success(copyToCache(uri, name).absolutePath)
        } catch (e: Exception) {
            result.error("copy_failed", "Could not read the selected file.", e.message)
        }
    }

    // --- Save a cache file to a user-chosen location (ACTION_CREATE_DOCUMENT) ---

    private fun startSaveToDevice(
        sourcePath: String,
        suggestedName: String,
        mimeType: String,
        result: MethodChannel.Result
    ) {
        if (pendingSave != null) {
            result.error("busy", "A save is already in progress.", null)
            return
        }
        pendingSave = result
        pendingSaveSource = sourcePath
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, suggestedName)
        }
        try {
            startActivityForResult(intent, REQUEST_SAVE_DOC)
        } catch (e: Exception) {
            pendingSave = null
            pendingSaveSource = null
            result.error("no_saver", "No place to save is available.", e.message)
        }
    }

    // --- Resolve a stored URI back to a fresh cache copy (reopen from recents) ---

    private fun resolveToCache(uriString: String, result: MethodChannel.Result) {
        deliverCopy(Uri.parse(uriString), result)
    }

    private fun deliverCopy(uri: Uri, result: MethodChannel.Result) {
        try {
            result.success(pdfPayload(uri))
        } catch (e: SecurityException) {
            result.error("no_access", "No permission to read this file.", e.message)
        } catch (e: Exception) {
            result.error("copy_failed", "Could not read the selected file.", e.message)
        }
    }

    // --- "Open with" / share intents ---

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = payloadFromIntent(intent) ?: return
        val sink = eventSink
        if (sink != null) {
            sink.success(payload)
        } else {
            initialIntentPayload = payload
        }
    }

    private fun consumeInitialIntent(): Map<String, Any?>? {
        val payload = initialIntentPayload
        initialIntentPayload = null
        return payload
    }

    /**
     * Turns a VIEW/SEND intent into something Dart can act on, or null if it isn't one.
     *
     * Every payload carries a `kind` so Dart knows where to send it:
     *  - `pdf`    — open it in the viewer (Phase 1).
     *  - `images` — build a PDF out of the pictures (Phase 6).
     *  - `text`   — build a PDF out of the text (Phase 6).
     *
     * Anything unreadable returns null rather than throwing: a share we cannot make sense of
     * must never take the app down (project rule).
     */
    private fun payloadFromIntent(intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        return try {
            when (intent.action) {
                Intent.ACTION_VIEW -> intent.data?.let {
                    tryPersistAccess(it, intent)
                    pdfPayload(it)
                }
                Intent.ACTION_SEND -> sendPayload(intent)
                Intent.ACTION_SEND_MULTIPLE -> sendMultiplePayload(intent)
                else -> null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun sendPayload(intent: Intent): Map<String, Any?>? {
        val uri: Uri? = intent.getParcelableExtra(Intent.EXTRA_STREAM)
        if (uri == null) {
            // Text shared straight from another app, with no file behind it.
            val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            return if (text.isNullOrBlank()) null else textPayload(text)
        }
        val mime = mimeOf(uri, intent.type)
        return when {
            mime == "application/pdf" -> {
                tryPersistAccess(uri, intent)
                pdfPayload(uri)
            }
            mime.startsWith("image/") -> imagesPayload(listOf(uri))
            mime.startsWith("text/") -> {
                val text = readText(uri)
                if (text.isNullOrBlank()) null else textPayload(text)
            }
            else -> null
        }
    }

    private fun sendMultiplePayload(intent: Intent): Map<String, Any?>? {
        val uris: List<Uri> = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
            ?: return null
        // Only pictures can be joined into one PDF; ignore anything else in the batch.
        val images = uris.filter { mimeOf(it, null).startsWith("image/") }
        return if (images.isEmpty()) null else imagesPayload(images)
    }

    private fun pdfPayload(uri: Uri): Map<String, Any?> {
        val name = queryDisplayName(uri) ?: "document.pdf"
        val cacheFile = copyToCache(uri, name)
        return mapOf(
            "kind" to "pdf",
            "uri" to uri.toString(),
            "name" to name,
            "size" to cacheFile.length(),
            "path" to cacheFile.absolutePath,
            "persisted" to hasLastingAccess(uri),
            "filePath" to sharedStoragePathOf(uri),
        )
    }

    /**
     * Where the file behind [uri] lives in shared storage, or null when that is not known.
     *
     * The same file reaches us with a different `content://` link from each app, so links
     * cannot tell two Recent entries apart. We open the link (read only) and ask Linux
     * where the open file points (`/proc/self/fd/<n>`). Streams (mail, chat apps) and
     * cloud files give no real path; then this returns null.
     *
     * The path is only compared, to keep one Recent entry per file. It is never used to
     * open or list files (scoped storage), and it is never logged.
     */
    private fun sharedStoragePathOf(uri: Uri): String? = try {
        contentResolver.openFileDescriptor(uri, "r")?.use { pfd ->
            normalizeSharedStoragePath(Os.readlink("/proc/self/fd/${pfd.fd}"))
        }
    } catch (_: Exception) {
        null
    }

    /**
     * Keeps read access to an "Open with" / shared PDF across restarts, when the sending
     * app allows it. Most senders give only short access, which ends when our app closes;
     * then this does nothing and Home offers to find the file again later.
     */
    private fun tryPersistAccess(uri: Uri, intent: Intent) {
        if (uri.scheme != "content") return
        if (intent.flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION == 0) return
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (_: Exception) {
            // Not allowed by the sender; short access still lets us open it now.
        }
    }

    /** True when we hold read access to [uri] that survives an app restart. */
    private fun hasLastingAccess(uri: Uri): Boolean = try {
        contentResolver.persistedUriPermissions.any { it.uri == uri && it.isReadPermission }
    } catch (_: Exception) {
        false
    }

    /**
     * Gives back every lasting file permission the app holds ("Delete all data").
     * Returns how many were released. One that fails is skipped, not fatal.
     */
    private fun releaseAllAccess(): Int {
        var released = 0
        for (permission in contentResolver.persistedUriPermissions) {
            var flags = 0
            if (permission.isReadPermission) flags = flags or Intent.FLAG_GRANT_READ_URI_PERMISSION
            if (permission.isWritePermission) flags = flags or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            try {
                contentResolver.releasePersistableUriPermission(permission.uri, flags)
                released++
            } catch (_: SecurityException) {
                // Already gone; nothing to release.
            }
        }
        return released
    }

    /** Copies each picture into the cache so PdfBox can read it by path. */
    private fun imagesPayload(uris: List<Uri>): Map<String, Any?>? {
        val paths = arrayListOf<String>()
        var total = 0L
        for (uri in uris) {
            try {
                val name = queryDisplayName(uri) ?: "image"
                val file = copyToCache(uri, name)
                paths.add(file.absolutePath)
                total += file.length()
            } catch (_: Exception) {
                // Skip the one we cannot read; the rest of the batch still works.
            }
        }
        if (paths.isEmpty()) return null
        val firstName = queryDisplayName(uris.first())?.substringBeforeLast('.')
        return mapOf(
            "kind" to "images",
            "name" to (if (firstName.isNullOrBlank()) "images" else firstName),
            "size" to total,
            "paths" to paths,
        )
    }

    private fun textPayload(text: String): Map<String, Any?> = mapOf(
        "kind" to "text",
        "name" to "text",
        "size" to text.toByteArray().size.toLong(),
        "text" to text,
    )

    /** The type of [uri], preferring what the sender declared. */
    private fun mimeOf(uri: Uri, declared: String?): String {
        val type = declared?.takeIf { !it.contains('*') } ?: contentResolver.getType(uri)
        return type ?: ""
    }

    /** Reads a shared text file, capped so a huge file cannot exhaust memory. */
    private fun readText(uri: Uri): String? = try {
        contentResolver.openInputStream(uri)?.use { input ->
            val bytes = ByteArray(MAX_SHARED_TEXT_BYTES)
            var filled = 0
            // One read() may return less than asked for even with more to come, so keep
            // going until the cap is reached or the stream ends.
            while (filled < bytes.size) {
                val read = input.read(bytes, filled, bytes.size - filled)
                if (read < 0) break
                filled += read
            }
            if (filled <= 0) null else String(bytes, 0, filled, Charsets.UTF_8)
        }
    } catch (_: Exception) {
        null
    }

    // --- Helpers ---

    private fun queryDisplayName(uri: Uri): String? {
        if (uri.scheme == "file") return uri.lastPathSegment
        var cursor: Cursor? = null
        return try {
            cursor = contentResolver.query(uri, null, null, null, null)
            if (cursor != null && cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) cursor.getString(idx) else null
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            cursor?.close()
        }
    }

    /** Copies the content behind [uri] into a fresh file in the app cache. */
    private fun copyToCache(uri: Uri, displayName: String): File {
        val dir = File(cacheDir, "opened").apply { mkdirs() }
        val safeName = displayName.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val outFile = File(dir, "${System.currentTimeMillis()}_$safeName")
        contentResolver.openInputStream(uri).use { input ->
            requireNotNull(input) { "Could not open the file stream." }
            outFile.outputStream().use { output -> input.copyTo(output) }
        }
        return outFile
    }

    /**
     * Opens the system share sheet for files in the app cache. [title] is the localized
     * heading sent from Dart; "Share via" is only a fallback for callers that send none.
     */
    private fun shareFiles(
        paths: List<String>,
        mimeType: String?,
        title: String?,
        result: MethodChannel.Result,
    ) {
        try {
            val uris = arrayListOf<Uri>()
            for (path in paths) {
                val file = File(path)
                if (!file.exists()) {
                    result.error("file_not_found", "File not found: $path", null)
                    return
                }
                val uri = androidx.core.content.FileProvider.getUriForFile(
                    this,
                    "${packageName}.fileprovider",
                    file
                )
                uris.add(uri)
            }

            val intent = if (uris.size == 1) {
                Intent(Intent.ACTION_SEND).apply {
                    type = mimeType ?: "*/*"
                    putExtra(Intent.EXTRA_STREAM, uris[0])
                }
            } else {
                Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                    type = mimeType ?: "*/*"
                    putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                }
            }
            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

            val chooserTitle = title?.takeIf { it.isNotBlank() } ?: "Share via"
            val chooser = Intent.createChooser(intent, chooserTitle).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(chooser)
            result.success(null)
        } catch (e: Exception) {
            result.error("share_failed", "Could not share files.", e.message)
        }
    }

    private fun shareText(text: String, result: MethodChannel.Result) {
        try {
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
            }
            val chooser = Intent.createChooser(intent, "Share via").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(chooser)
            result.success(null)
        } catch (e: Exception) {
            result.error("share_failed", "Could not share text.", e.message)
        }
    }

    private companion object {
        const val REQUEST_PICK_PDF = 4201
        const val REQUEST_PICK_PDFS = 4202
        const val REQUEST_SAVE_DOC = 4203
        const val REQUEST_PICK_CERT = 4204
        const val REQUEST_PICK_FOLDER = 4205
        const val REQUEST_PICK_IMAGE = 4206

        /** Picture types offered when importing a signature image. */
        val IMAGE_MIME_TYPES = arrayOf("image/png", "image/jpeg", "image/webp")

        /**
         * Types shown when picking a certificate (Phase 7). Certificates travel under a
         * spread of types and often none at all, so `application/octet-stream` and
         * `text/plain` are included — without them, a perfectly good `.pem` can be greyed
         * out in the picker and look broken.
         */
        val CERT_MIME_TYPES = arrayOf(
            "application/x-x509-ca-cert",
            "application/x-x509-user-cert",
            "application/pkix-cert",
            "application/octet-stream",
            "text/plain",
        )

        /** Most shared text we will take in (Phase 6). Past this the PDF would be absurd. */
        const val MAX_SHARED_TEXT_BYTES = 2 * 1024 * 1024
    }
}
