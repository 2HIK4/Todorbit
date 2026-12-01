package io.github.hik4.todorbit

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Locale
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

internal const val SMART_IMPORT_MIME = "application/vnd.todorbit.import+json"
// GitHub in-app updates use 703 and 704 for their activity results.
internal const val SMART_IMPORT_PICKER = 705

private const val MAX_BYTES = 1024 * 1024
private const val MAX_URI = 8192
private const val PENDING = "todorbit.import.pending"
private const val LEASED = "todorbit.import.leased"
private const val PROFILE = "todorbit.import.profile"
private const val PICKER_PROFILE = "todorbit.import.picker_profile"

internal fun isSmartImportName(name: String?): Boolean =
    name != null && name.length <= 1024 && name.endsWith(".todorbit", ignoreCase = true)

/** Holds one transient grant and reads it only when requested by foreground Flutter. */
internal class SmartImportDelivery(private val activity: Activity) {
    companion object {
        // A provider stuck in a read cannot occupy the picker, UI, or Shared Inbox.
        private val reads = ThreadPoolExecutor(
            0, 1, 10, TimeUnit.SECONDS, SynchronousQueue(),
        ) { work -> Thread(work, "Todorbit import reader").apply { isDaemon = true } }
        private val cancellations = ThreadPoolExecutor(
            0, 1, 10, TimeUnit.SECONDS, SynchronousQueue(),
        ) { work -> Thread(work, "Todorbit import cancellation").apply { isDaemon = true } }
    }

    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var ready = false
    private var profile: String? = null
    private var restoredProfile: String? = null
    private var pickerProfile: String? = null
    private var pending: Candidate? = null
    private var active: Uri? = null
    private var leased: Candidate? = null
    private var overflow = false
    private var picker: MethodChannel.Result? = null
    private var running: CancellationSignal? = null

    fun connect(messenger: BinaryMessenger) {
        if (!BuildConfig.SMART_IMPORT_ENABLED) return
        channel = MethodChannel(messenger, "todorbit/smart_import").apply {
            setMethodCallHandler { call, reply ->
                when (call.method) {
                    "ready" -> {
                        val nextProfile = call.arguments as? String
                        val profileReplaced = ready ||
                            (restoredProfile != null && nextProfile != null && nextProfile != restoredProfile)
                        if (profileReplaced) {
                            // A new foreground profile in the same engine or recreated host
                            // must not inherit another host's queued file or delayed picker.
                            leased = null
                            pending = null
                            overflow = false
                            picker?.success(null)
                            picker = null
                            running?.let(::cancel)
                            running = null
                            active = null
                        }
                        if (pending?.profile != null && nextProfile != null && pending?.profile != nextProfile) {
                            pending = null
                            overflow = false
                        }
                        if (leased?.profile != null && nextProfile != null && leased?.profile != nextProfile) {
                            leased = null
                        }
                        profile = nextProfile
                        ready = true
                        reply.success(null)
                        notifyFlutter()
                    }
                    "take" -> {
                        val candidate = pending
                        if (candidate == null || leased != null) {
                            reply.success(null)
                        } else {
                            pending = null
                            leased = candidate
                            read(candidate, reply)
                        }
                    }
                    "acknowledge" -> {
                        leased = null
                        reply.success(null)
                        notifyFlutter()
                    }
                    "pick" -> pick(reply)
                    else -> reply.notImplemented()
                }
            }
        }
    }

    fun restore(state: Bundle?, launch: Intent?) {
        if (!BuildConfig.SMART_IMPORT_ENABLED) return
        if (state == null) {
            launch?.let(::accept)
        } else {
            restoredProfile = state.getString(PROFILE)
            pickerProfile = state.getString(PICKER_PROFILE) ?: restoredProfile
            val waiting = savedCandidate(state, PENDING)
            val interrupted = savedCandidate(state, LEASED)
            pending = interrupted ?: waiting
            overflow = interrupted != null && waiting != null && interrupted.uri != waiting.uri
        }
        notifyFlutter()
    }

    fun save(state: Bundle) {
        fun saveCandidate(key: String, candidate: Candidate) {
            state.putString(key, candidate.uri.toString())
            state.putBoolean("$key.typed", candidate.typed)
            candidate.profile?.let { state.putString("$key.profile", it) }
        }
        profile?.let { state.putString(PROFILE, it) }
        (pickerProfile ?: restoredProfile)?.let { state.putString(PICKER_PROFILE, it) }
        pending?.let { saveCandidate(PENDING, it) }
        leased?.let { saveCandidate(LEASED, it) }
    }

    private fun savedCandidate(state: Bundle, key: String): Candidate? =
        state.getString(key)?.takeIf { it.length <= MAX_URI }?.let {
            Candidate(Uri.parse(it), state.getBoolean("$key.typed"), state.getString("$key.profile"))
        }

    /** Content VIEWs go through this boundary before other app deep links. */
    fun accept(intent: Intent): Boolean {
        val uri = intent.data ?: return false
        if (intent.action != Intent.ACTION_VIEW || uri.scheme != "content") return false
        if (BuildConfig.SMART_IMPORT_ENABLED) {
            queue(Candidate(uri, intent.type == SMART_IMPORT_MIME, profile))
        }
        return true
    }

    private fun queue(candidate: Candidate) {
        val uri = candidate.uri
        if (uri.scheme != "content" || uri.toString().length > MAX_URI ||
            uri == pending?.uri || uri == leased?.uri || uri == active) return
        if (pending == null) pending = candidate else overflow = true
        notifyFlutter()
    }

    fun notifyFlutter() {
        if (!ready) return
        if (overflow) {
            channel?.invokeMethod("overflow", null)
            overflow = false
        }
        if (pending != null) channel?.invokeMethod("available", null)
    }

    private fun pick(reply: MethodChannel.Result) {
        if (picker != null || running != null) {
            reply.error("busy", "A file opening is already active", null)
            return
        }
        picker = reply
        pickerProfile = profile
        restoredProfile = null
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
            .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(SMART_IMPORT_MIME, "application/octet-stream", "application/json"))
        try {
            activity.startActivityForResult(intent, SMART_IMPORT_PICKER)
        } catch (_: Exception) {
            picker = null
            pickerProfile = null
            reply.error("unavailable", "No document picker is available", null)
        }
    }

    fun picked(resultCode: Int, data: Intent?) {
        val reply = picker
        val origin = pickerProfile ?: restoredProfile
        picker = null
        pickerProfile = null
        restoredProfile = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            reply?.success(null)
            return
        }
        if (ready && origin != null && profile != null && origin != profile) {
            reply?.error("unavailable", "Profile changed before file selection completed", null)
            return
        }
        val candidate = Candidate(uri, data.type == SMART_IMPORT_MIME, origin ?: profile)
        if (reply != null) {
            read(candidate, reply)
        } else if (BuildConfig.SMART_IMPORT_ENABLED) {
            // The result can outlive the Flutter reply on Activity recreation.
            queue(candidate)
        }
    }

    private fun canRead(uri: Uri): Boolean {
        val authority = uri.authority?.lowercase(Locale.ROOT).orEmpty()
        val own = activity.packageName.lowercase(Locale.ROOT)
        return uri.scheme == "content" && uri.toString().length <= MAX_URI &&
            authority.isNotEmpty() && authority != own && !authority.startsWith("$own.") &&
            activity.checkUriPermission(
                uri, Process.myPid(), Process.myUid(), Intent.FLAG_GRANT_READ_URI_PERMISSION,
            ) == PackageManager.PERMISSION_GRANTED
    }

    private fun read(candidate: Candidate, reply: MethodChannel.Result) {
        val uri = candidate.uri
        if (!canRead(uri) || running != null) {
            reply.error("unavailable", "File permission is unavailable", null)
            return
        }
        val signal = CancellationSignal()
        running = signal
        active = uri
        val timeout = Runnable {
            if (running === signal) {
                running = null
                active = null
                cancel(signal)
                reply.error("unavailable", "The file provider did not respond", null)
            }
        }
        main.postDelayed(timeout, 12000)
        try {
            reads.execute {
                var error: String? = null
                val bytes = try {
                    val resolver = activity.contentResolver
                    val name = try {
                        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null, signal)
                            ?.use { if (it.moveToFirst()) it.getString(0) else null }
                    } catch (_: IllegalArgumentException) {
                        null
                    }
                    signal.throwIfCanceled()
                    val typed = candidate.typed || resolver.getType(uri) == SMART_IMPORT_MIME
                    if (!isSmartImportName(name) && (!typed || !name.isNullOrBlank())) {
                        throw ReadError("extension")
                    }
                    resolver.openAssetFileDescriptor(uri, "r", signal)?.use { descriptor ->
                        if (descriptor.length > MAX_BYTES) throw ReadError("limit")
                        val buffer = ByteArray(16 * 1024)
                        val contents = ByteArrayOutputStream()
                        descriptor.createInputStream().use { stream ->
                            while (true) {
                                signal.throwIfCanceled()
                                val count = stream.read(buffer)
                                if (count < 0) break
                                if (count == 0) throw ReadError("unavailable")
                                if (count > MAX_BYTES - contents.size()) throw ReadError("limit")
                                contents.write(buffer, 0, count)
                            }
                        }
                        contents.toByteArray()
                    } ?: throw ReadError("unavailable")
                } catch (failure: ReadError) {
                    error = failure.code
                    null
                } catch (_: Exception) {
                    error = "unavailable"
                    null
                }
                main.post {
                    if (running === signal) {
                        main.removeCallbacks(timeout)
                        running = null
                        active = null
                        if (error == null) reply.success(bytes)
                        else reply.error(error!!, "The import file could not be read", null)
                    }
                }
            }
        } catch (_: RejectedExecutionException) {
            main.removeCallbacks(timeout)
            running = null
            active = null
            reply.error("unavailable", "The file reader is busy", null)
        }
    }

    fun disconnect() {
        picker?.success(null)
        picker = null
        running?.let(::cancel)
        running = null
        active = null
        ready = false
        channel?.setMethodCallHandler(null)
        channel = null
    }

    private fun cancel(signal: CancellationSignal) {
        // Cancellation may call into the provider. Keep that work off the UI.
        try {
            cancellations.execute { signal.cancel() }
        } catch (_: RejectedExecutionException) {
            // A provider is already blocking cancellation. Reads remain bounded.
        }
    }

    private data class Candidate(val uri: Uri, val typed: Boolean, val profile: String? = null)

    private class ReadError(val code: String) : Exception()
}
