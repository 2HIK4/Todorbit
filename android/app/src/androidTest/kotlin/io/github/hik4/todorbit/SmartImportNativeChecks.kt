package io.github.hik4.todorbit

import android.app.Activity
import android.app.Application
import android.app.Instrumentation
import android.database.sqlite.SQLiteDatabase
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.FileObserver
import android.os.SystemClock
import android.system.Os
import android.util.Base64
import org.json.JSONObject
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Hosted runner only. The default app and production APK expose none of these controls. */
internal class SmartImportNativeChecks(private val runner: Instrumentation) {
    fun run(scenario: String): Bundle {
        check(BuildConfig.DEBUG && BuildConfig.SMART_IMPORT_ENABLED)
        check(Build.HARDWARE in listOf("ranchu", "goldfish"))
        check(scenario in setOf("activity-recreation", "grant-revocation", "delayed-picker", "interrupted-lease", "app-lock", "profile-transition"))
        val directory = File(runner.targetContext.cacheDir, "tdat-native")
        check(directory.mkdir())
        val requests = setOf(
            "baseline", "pick", "cover", "observe-lock", "acknowledge-lock", "recreate", "verify",
        ).associateWith { CountDownLatch(1) }
        val observer = object : FileObserver(directory, FileObserver.CREATE) {
            override fun onEvent(event: Int, path: String?) {
                requests[path]?.countDown()
            }
        }
        observer.startWatching()
        try {
            if (scenario == "app-lock") seedLock()
            mark(directory, "ready")
            await(requests.getValue("baseline"), "baseline")
            val before = plannerCounts()
            check(before.values.all { it == 0L }) { "Expected an empty synthetic planner: $before" }
            mark(directory, "baseline-ready")
            if (scenario in setOf("delayed-picker", "profile-transition")) {
                await(requests.getValue("pick"), "pick")
                openFixture("picker", SMART_IMPORT_PICKER)
                mark(directory, "picker-started")
            }
            if (scenario == "app-lock") {
                await(requests.getValue("cover"), "cover")
                openFixture("overlay", SMART_IMPORT_PICKER + 1)
                mark(directory, "covered")
                await(requests.getValue("observe-lock"), "observe-lock")
                check(leasedUri() == "content://io.tdat.fixtures.todorbit/locked") {
                    "Expected the original lease while the app is locked"
                }
                mark(directory, "lock-lease-observed")
                await(requests.getValue("acknowledge-lock"), "acknowledge-lock")
                val deadline = SystemClock.elapsedRealtime() + 12_000
                while (leasedUri() != null) {
                    check(SystemClock.elapsedRealtime() < deadline) {
                        "The old read was not acknowledged while App Lock was visible"
                    }
                    SystemClock.sleep(100)
                }
                mark(directory, "lock-acknowledged")
            }
            if (scenario !in setOf("grant-revocation", "app-lock")) {
                await(requests.getValue("recreate"), "recreate")
                if (scenario == "profile-transition") {
                    cloneLegacyProfile(before)
                    File(runner.targetContext.filesDir, "TodoPilot/legacy-profile.json")
                        .writeText("""{"profile":"todopilot-upgrade-v1"}""")
                }
                recreate(expectLease = scenario == "interrupted-lease")
                if (scenario == "profile-transition") waitForLegacyDatabase()
                mark(directory, "recreated")
            }
            await(requests.getValue("verify"), "verify")
            if (scenario == "profile-transition") {
                runner.waitForIdleSync()
                val alternate = File(runner.targetContext.filesDir, "Life Manager")
                check(File(alternate, "smart_import").list().orEmpty().none { it.startsWith("draft-") }) {
                    "A picker from the old profile created a draft in the replacement profile"
                }
                check(plannerCounts("Life Manager") == before)
            }
            val after = plannerCounts()
            check(after == before) { "Unexpected planner records: $after" }
            return Bundle().apply {
                putString("plannerCounts", after.entries.joinToString(",") { "${it.key}=${it.value}" })
                putString("nativeScenario", scenario)
                if (scenario == "interrupted-lease") putBoolean("restoredLeaseBundle", true)
                if (scenario == "app-lock") putBoolean("lockedLeaseAcknowledged", true)
                if (scenario == "profile-transition") putBoolean("replacementProfileVerified", true)
            }
        } finally {
            observer.stopWatching()
        }
    }

    private fun openFixture(mode: String, requestCode: Int) {
        runner.runOnMainSync {
            checkNotNull(MainActivity.currentInstance).startActivityForResult(
                Intent().setClassName("io.github.hik4.todorbit.test",
                    "io.github.hik4.todorbit.SmartImportFixtureActivity").putExtra("mode", mode),
                requestCode,
            )
        }
    }

    private fun leasedUri(): String? {
        var uri: String? = null
        runner.runOnMainSync {
            val activity = checkNotNull(MainActivity.currentInstance)
            val state = Bundle()
            runner.callActivityOnSaveInstanceState(activity, state)
            uri = state.getString("todorbit.import.leased")
        }
        return uri
    }

    private fun cloneLegacyProfile(before: Map<String, Long>) {
        val files = runner.targetContext.filesDir
        val replacement = File(files, "Life Manager")
        check(replacement.mkdir())
        val active = File(files, "TodoPilot/life_manager.sqlite")
        val clone = File(replacement, "life_manager.sqlite")
        SQLiteDatabase.openDatabase(
            active.path,
            null,
            SQLiteDatabase.OPEN_READWRITE or SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING,
        ).use {
            it.execSQL("VACUUM INTO ?", arrayOf(clone.path))
        }
        check(plannerCounts("Life Manager") == before)
    }

    private fun waitForLegacyDatabase() {
        val path = File(runner.targetContext.filesDir, "Life Manager/life_manager.sqlite").canonicalPath
        val deadline = SystemClock.elapsedRealtime() + 25_000
        // This check runs before this instrumentation opens the cloned DB again.
        while (SystemClock.elapsedRealtime() < deadline) {
            if (File("/proc/self/fd").listFiles().orEmpty().any {
                try { Os.readlink(it.path) == path } catch (_: android.system.ErrnoException) { false }
            }) return
            SystemClock.sleep(25)
        }
        error("Flutter did not open the replacement profile database")
    }

    private fun seedLock() {
        val profile = File(runner.targetContext.filesDir, "TodoPilot")
        check(!profile.exists() && profile.mkdir())
        val salt = ByteArray(16) { (it + 1).toByte() }
        val pin = PBEKeySpec("257913".toCharArray(), salt, 210_000, 256)
        val verifier = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(pin).encoded
        pin.clearPassword()
        File(profile, "privacy-settings.json").writeText(JSONObject().apply {
            put("enabled", true)
            put("salt", Base64.encodeToString(salt, Base64.NO_WRAP))
            put("verifier", Base64.encodeToString(verifier, Base64.NO_WRAP))
            put("lockOnLaunch", false)
            put("lockOnInactive", true)
            put("inactivityMinutes", 120)
        }.toString())
    }

    private fun await(latch: CountDownLatch, event: String) {
        check(latch.await(75, TimeUnit.SECONDS)) { "Timed out waiting for $event" }
    }

    private fun mark(directory: File, value: String) {
        File(directory, "state").writeText(value)
    }

    private fun plannerCounts(profile: String = "TodoPilot"): Map<String, Long> {
        val file = File(runner.targetContext.filesDir, "$profile/life_manager.sqlite")
        val tables = listOf("tasks", "fixed_events", "work_sessions", "sync_journal", "smart_import_receipts")
        return SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { database ->
            tables.associateWith { table ->
                database.rawQuery("SELECT COUNT(*) FROM $table", null).use { cursor ->
                    check(cursor.moveToFirst())
                    cursor.getLong(0)
                }
            }
        }
    }

    private fun recreate(expectLease: Boolean) {
        val restored = CountDownLatch(1)
        val destroyed = CountDownLatch(1)
        val application = runner.targetContext.applicationContext as Application
        lateinit var original: MainActivity
        val callbacks = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityCreated(activity: Activity, state: Bundle?) {
                if (activity is MainActivity && activity !== original && state != null &&
                    (!expectLease || state.getString("todorbit.import.leased") ==
                        "content://io.tdat.fixtures.todorbit/lease")) {
                    restored.countDown()
                }
            }
            override fun onActivityDestroyed(activity: Activity) {
                if (activity === original) destroyed.countDown()
            }
            override fun onActivityStarted(activity: Activity) = Unit
            override fun onActivityResumed(activity: Activity) = Unit
            override fun onActivityPaused(activity: Activity) = Unit
            override fun onActivityStopped(activity: Activity) = Unit
            override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
        }
        runner.runOnMainSync {
            original = checkNotNull(MainActivity.currentInstance)
            application.registerActivityLifecycleCallbacks(callbacks)
            original.recreate()
        }
        try {
            await(destroyed, "original activity destruction")
            await(restored, "new activity restored from Bundle")
        } finally {
            runner.runOnMainSync { application.unregisterActivityLifecycleCallbacks(callbacks) }
        }
    }
}
