package io.github.hik4.todorbit

import android.Manifest
import android.app.Activity
import android.hardware.biometrics.BiometricPrompt
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import android.webkit.MimeTypeMap
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.api.ApiException

class MainActivity : FlutterActivity() {
    companion object {
        var currentInstance: MainActivity? = null
        fun notifySharedInboxUpdated() {
            currentInstance?.let { activity ->
                activity.runOnUiThread {
                    try {
                        activity.bridge.invokeMethod("sharedInboxUpdated", null)
                    } catch (_: Exception) {}
                }
            }
        }
    }

    private lateinit var bridge: MethodChannel
    private var documentResult: MethodChannel.Result? = null
    private var exportPath: String? = null
    private var permissionResult: MethodChannel.Result? = null
    private var initialLink: String? = null
    private var googleResult: MethodChannel.Result? = null
    private var googleToken: String? = null
    private var googleResolutionOpen = false
    private var activityVisible = false
    private var biometricCancellation: CancellationSignal? = null
    private var activeAuthResult: MethodChannel.Result? = null
    private var currentAuthSessionId = 0L
    private lateinit var updater: AndroidUpdater
    private val smartImport by lazy { SmartImportDelivery(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        currentInstance = this
        smartImport.restore(savedInstanceState, intent)
        if (intent.data?.scheme != "content") {
            intent.getStringExtra("alarmKey")?.let{AlarmDelivery.act(this,it,0);intent.removeExtra("alarmKey")}
        }
        // Apply the persisted policy before Flutter's first frame, including
        // startup failures or a slow database migration/restore review.
        if (AndroidSurfaces.privacy(this).optBoolean("enabled", true)) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun onStart() {
        super.onStart()
        activityVisible = true
        val context = applicationContext
        AndroidSurfaces.enqueue {
            try {
                AndroidSurfaces.updateWidgets(context)
                AndroidSurfaces.scheduleRefresh(context)
            } catch (error: Exception) {
                android.util.Log.w("TodorbitWidgets", "Resume refresh failed", error)
            }
        }
    }
    override fun onStop() {
        activityVisible = false
        AndroidSurfaces.foregroundUnlocked = false
        biometricCancellation?.cancel()
        biometricCancellation = null
        activeAuthResult?.let { old ->
            activeAuthResult = null
            try { old.success(false) } catch (_: Exception) {}
        }
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initialLink = AndroidSurfaces.plannerLink(intent?.data)
        smartImport.connect(flutterEngine.dartExecutor.binaryMessenger)
        bridge = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "todorbit/android")
        updater = AndroidUpdater(this)
        bridge.setMethodCallHandler { call, result ->
            if (updater.handle(call, result)) return@setMethodCallHandler
            when (call.method) {
                "sharedInboxList", "sharedInboxDelete", "sharedInboxClear",
                "sharedInboxRecover", "sharedInboxImportFile", "sharedInboxImportBytes" -> {
                    SharedInboxWorker.enqueue {
                        try {
                            val storage = SharedInboxStorage(File(filesDir, "TodoPilot/shared_inbox"))
                            val response = when (call.method) {
                                "sharedInboxList" -> storage.list()
                                "sharedInboxDelete" -> {
                                    storage.delete((call.arguments as List<*>).map { it as String }.toSet())
                                    null
                                }
                                "sharedInboxClear" -> {
                                    storage.delete(null)
                                    null
                                }
                                "sharedInboxRecover" -> {
                                    storage.recover()
                                    null
                                }
                                else -> {
                                    val name = checkNotNull(call.argument<String>("name"))
                                    val mime = checkNotNull(call.argument<String>("mime"))
                                    storage.importFile(name, mime) {
                                        if (call.method == "sharedInboxImportBytes") {
                                            checkNotNull(call.argument<ByteArray>("bytes")).inputStream()
                                        } else {
                                            val source = File(checkNotNull(call.argument<String>("path")))
                                            require(java.nio.file.Files.isRegularFile(
                                                source.toPath(), java.nio.file.LinkOption.NOFOLLOW_LINKS
                                            ))
                                            source.inputStream()
                                        }
                                    }.entry.toString()
                                }
                            }
                            result.success(response)
                        } catch (_: Exception) {
                            result.error("sharedInbox", "Shared Inbox storage could not complete the action.", null)
                        }
                    }
                }
                "dataRoot" -> result.success(filesDir.absolutePath)
                "scheduleSync" -> {
                    val args=call.arguments as? Map<*,*>
                    ReminderRefreshJob.scheduleSync(this,args?.get("enabled")==true,args?.get("immediate")==true)
                    result.success(null)
                }
                "initialLink" -> result.success(initialLink)
                "ackLink" -> { if(initialLink == call.arguments) {initialLink = null; intent.data = null}; result.success(null) }
                "alarmSettingsChanged" -> {AlarmSoundService.instance?.reconcile(); result.success(null)}
                "alarmAccess" -> result.success(AlarmDelivery.exact(this))
                "requestAlarmAccess" -> {
                    if(Build.VERSION.SDK_INT>=31 && !AlarmDelivery.exact(this))
                        startActivity(Intent(android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,android.net.Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "notificationsAllowed" -> result.success(notificationsAllowed())
                "claimWidgetAction" -> {
                    AndroidSurfaces.enqueue {
                        try { result.success(AndroidSurfaces.claimWidgetAction(this,call.arguments as String)) }
                        catch (_: Exception) { result.error("widget", "Widget action expired. Open Todorbit to refresh.", null) }
                    }
                }
                "reminderReceipts" -> result.success(AndroidSurfaces.reminderReceipts(this))
                "requestNotifications" -> {
                    if (Build.VERSION.SDK_INT < 33 || notificationsAllowed()) result.success(notificationsAllowed())
                    else if (permissionResult != null) result.error("busy", "Permission request already open", null)
                    else { permissionResult = result; requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 700) }
                }
                "protectScreen" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "uiUnlocked" -> {AndroidSurfaces.foregroundUnlocked=activityVisible && call.arguments == true; result.success(null)}
                "authenticate" -> authenticate(result)
                "googleAuthorize" -> googleAuthorize(result,call.argument<Boolean>("interactive") == true,call.argument<Boolean>("force") == true,call.argument<String>("account"))
                "googleCancel" -> { googleResult?.error("canceled","Google authorization canceled",null); googleResult=null; result.success(null) }
                "googleDisconnect" -> { googleToken?.let {Identity.getAuthorizationClient(this).clearToken(ClearTokenRequest.builder().setToken(it).build())}; googleToken=null; result.success(null) }
                "importDocument" -> document(result, null, call.arguments as? String ?: "*/*", null)
                "releaseImportedDocument" -> {
                    try {
                        val file=File(call.arguments as String).canonicalFile
                        val imports=File(cacheDir,"imports").canonicalFile
                        val parent=file.parentFile
                        require(parent != null && parent.parentFile==imports)
                        UUID.fromString(parent.name)
                        if(file.exists()) check(file.isFile && file.delete())
                        if(parent.listFiles()?.isEmpty()==true) parent.delete()
                        result.success(null)
                    } catch (_: Exception) { result.error("document","Temporary import could not be released",null) }
                }
                "openPrivateFile" -> {
                    try {
                        val file=File(call.arguments as String).canonicalFile
                        val uri=FileProvider.getUriForFile(this,"$packageName.files",file)
                        val mime=MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase()) ?: "application/octet-stream"
                        startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri,mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                        result.success(null)
                    } catch (_: Exception) {result.error("open","No application can open this attachment",null)}
                }
                "exportDocument" -> document(result, call.argument<String>("path"), call.argument<String>("mime") ?: "application/octet-stream", call.argument<String>("name"))
                "publish" -> {
                    AndroidSurfaces.enqueue {
                        try {
                            val source = call.arguments as String
                            require(source.length <= 2_000_000)
                            AndroidSurfaces.publish(this,source)
                            result.success(null)
                        } catch (_: Exception) { result.error("publish", "Android surfaces could not be updated", null) }
                    }
                }
                "notificationSettings" -> {
                    startActivity(Intent("android.settings.APP_NOTIFICATION_SETTINGS").putExtra("android.provider.extra.APP_PACKAGE", packageName)); result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        AndroidSurfaces.scheduleRefresh(this)
        ReminderRefreshJob.schedule(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (smartImport.accept(intent)) return
        intent.getStringExtra("alarmKey")?.let{AlarmDelivery.act(this,it,0);intent.removeExtra("alarmKey")}
        setIntent(intent)
        AndroidSurfaces.plannerLink(intent.data)?.let { initialLink = it; bridge.invokeMethod("openLink", it) }
    }

    private fun notificationsAllowed(): Boolean = getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 700) { permissionResult?.success(notificationsAllowed()); permissionResult = null }
    }

    private fun document(result: MethodChannel.Result, source: String?, mime: String, name: String?) {
        if (documentResult != null) { result.error("busy", "A document picker is already open", null); return }
        if (source != null) {
            val candidate = File(source).canonicalFile
            // Flutter's Directory.systemTemp uses getCodeCacheDir(), which is
            // app-private too. Keep canonical, separator-bounded checks for all
            // three roots so temporary SQLite/settings exports reach SAF.
            val privateRoots = listOf(filesDir, cacheDir, codeCacheDir)
            if (privateRoots.none { candidate.path.startsWith(it.canonicalPath + File.separator) }) {
                result.error("path", "Only app-private exports are supported", null); return
            }
        }
        documentResult = result
        exportPath = source
        val picker = Intent(if (source == null) Intent.ACTION_OPEN_DOCUMENT else Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE).setType(mime)
        if (source != null) picker.putExtra(Intent.EXTRA_TITLE, name ?: "Todorbit-backup.sqlite")
        try { startActivityForResult(picker, 701) }
        catch (_: Exception) { documentResult = null; exportPath = null; result.error("picker", "No document picker is available", null) }
    }

    @Deprecated("Android activity-result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (updater.onActivityResult(requestCode, resultCode)) return
        if (requestCode == SMART_IMPORT_PICKER) {
            smartImport.picked(resultCode, data)
            return
        }
        if(requestCode == 702) {
            googleResolutionOpen = false
            val reply=googleResult ?: return
            googleResult=null
            try {
                if(resultCode != Activity.RESULT_OK || data==null) throw IllegalStateException()
                googleToken=Identity.getAuthorizationClient(this).getAuthorizationResultFromIntent(data).accessToken
                reply.success(googleToken)
            } catch (_: Exception) {reply.error("canceled","Google authorization was canceled or permission was denied. Your existing backups are unchanged.",null)}
            return
        }
        if (requestCode != 701) return
        val reply = documentResult ?: return
        val source = exportPath
        documentResult = null; exportPath = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { reply.success(if(source == null) null else false); return }
        Thread {
            try {
                if (source == null) {
                    var displayName="document.import"
                    contentResolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use { cursor ->
                        if(cursor.moveToFirst()) displayName=cursor.getString(0) ?: displayName
                    }
                    displayName=displayName.replace(Regex("[^a-zA-Z0-9._ -]"),"_").takeLast(120)
                    if(displayName.isBlank() || displayName == "." || displayName == "..") displayName="document.import"
                    val directory=File(cacheDir,"imports/${UUID.randomUUID()}"); check(directory.mkdirs())
                    val target=File(directory,displayName)
                    try {
                        contentResolver.openInputStream(uri)!!.use { input ->
                            target.outputStream().use { out ->
                                val buffer = ByteArray(65536); var total = 0L
                                while (true) { val count = input.read(buffer); if(count < 0) break
                                    total += count; require(total <= 128L * 1024 * 1024) { "Document exceeds 128 MiB" }; out.write(buffer,0,count) }
                            }
                        }
                        runOnUiThread { reply.success(target.absolutePath) }
                    } catch (e: Exception) { target.delete(); throw e }
                } else {
                    contentResolver.openOutputStream(uri, "wt")!!.use { out -> File(source).inputStream().use { it.copyTo(out) } }
                    runOnUiThread { reply.success(true) }
                }
            } catch (_: Exception) { runOnUiThread { reply.error("document", "Document could not be read or written", null) } }
        }.start()
    }

    private fun authenticate(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 28) { result.success(false); return }
        if (!activityVisible) { result.success(false); return }

        // Cancel and cleanly dismiss any superseded authentication session
        biometricCancellation?.cancel()
        biometricCancellation = null
        activeAuthResult?.let { old ->
            activeAuthResult = null
            try { old.success(false) } catch (_: Exception) {}
        }

        val sessionId = ++currentAuthSessionId
        val signal = CancellationSignal()
        biometricCancellation = signal
        activeAuthResult = result
        var answered = false

        fun finishAuth(success: Boolean) {
            if (answered) return
            answered = true
            if (biometricCancellation === signal) biometricCancellation = null
            if (activeAuthResult === result) activeAuthResult = null
            try { result.success(success) } catch (_: Exception) {}
        }

        val builder = BiometricPrompt.Builder(this).setTitle("Unlock Todorbit")
        if (Build.VERSION.SDK_INT >= 30) {
            builder.setAllowedAuthenticators(
                android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
            )
        } else {
            builder.setNegativeButton("Cancel", mainExecutor) { _, _ ->
                finishAuth(false)
            }
        }

        try {
            builder.build().authenticate(signal, mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(value: BiometricPrompt.AuthenticationResult) {
                    // Strictly verify session validity:
                    // 1. Must match current session ID
                    // 2. Must be the exact active cancellation signal
                    // 3. Signal must NOT be canceled
                    // 4. Activity must still be visible/resumed
                    val isCurrentSession = BiometricSessionValidator.isValidSession(
                        callbackSessionId = sessionId,
                        currentSessionId = currentAuthSessionId,
                        signalMatches = (biometricCancellation === signal),
                        isCanceled = signal.isCanceled,
                        activityVisible = activityVisible
                    )
                    finishAuth(isCurrentSession)
                }

                override fun onAuthenticationError(code: Int, message: CharSequence) {
                    finishAuth(false)
                }
            })
        } catch (_: Exception) {
            finishAuth(false)
        }
    }

    private fun googleAuthorize(result: MethodChannel.Result, interactive: Boolean, force: Boolean, account: String?) {
        if (BuildConfig.FLAVOR == "dev") {
            result.error("unavailable", "Drive connections are disabled in Todorbit Dev.", null)
            return
        }
        if(googleResult!=null || googleResolutionOpen) {result.error("busy","Google authorization is already open. Close the Google account screen before trying again.",null); return}
        val availability = GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(this)
        if (availability != ConnectionResult.SUCCESS) {
            result.error("services", "Google Drive needs installed and up-to-date Google Play services. Update Play services or use local backups on this device.", null); return
        }
        googleResult=result
        val client=Identity.getAuthorizationClient(this)
        fun request() {
            client.authorize(driveAuthorizationRequest(interactive,account)).addOnSuccessListener { authorization ->
                if(googleResult !== result) return@addOnSuccessListener
                if(authorization.hasResolution()) {
                    if(!interactive) {googleResult=null; result.error("reconnect","Google access expired or was revoked. Reconnect Google Drive to authorize again.",null)}
                    else try {googleResolutionOpen=true; startIntentSenderForResult(authorization.pendingIntent!!.intentSender,702,null,0,0,0)}
                    catch (_: Exception) {googleResolutionOpen=false; googleResult=null; result.error("google","Google sign-in could not open",null)}
                } else {googleToken=authorization.accessToken; googleResult=null; result.success(googleToken)}
            }.addOnFailureListener { failure ->
                if(googleResult === result) {
                    googleResult=null
                    val status=(failure as? ApiException)?.statusCode
                    result.error(if(status == 7) "network" else "reconnect",
                        if(status == 7) "No internet connection. Connect to the internet and try Google Drive again. Local backups remain available."
                        else "Google authorization unavailable or denied. Reconnect; if this persists, the publisher must verify the registered package and signing certificate.",null)
                }
            }
        }
        if(force && googleToken!=null) client.clearToken(ClearTokenRequest.builder().setToken(googleToken!!).build()).addOnCompleteListener {request()}
        else request()
    }

    override fun onPause() {
        biometricCancellation?.cancel()
        biometricCancellation = null
        activeAuthResult?.let { old ->
            activeAuthResult = null
            try { old.success(false) } catch (_: Exception) {}
        }
        super.onPause()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        smartImport.save(outState)
        super.onSaveInstanceState(outState)
    }

    override fun onDestroy() {
        smartImport.disconnect()
        biometricCancellation?.cancel()
        biometricCancellation = null
        activeAuthResult?.let { old ->
            activeAuthResult = null
            try { old.success(false) } catch (_: Exception) {}
        }
        if (currentInstance === this) currentInstance = null
        super.onDestroy()
    }
}
