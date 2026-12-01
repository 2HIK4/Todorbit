package io.github.hik4.todorbit

import android.app.Activity
import android.app.Application
import android.app.Instrumentation
import android.database.sqlite.SQLiteDatabase
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.FileObserver
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Hosted runner only. The default app and production APK expose none of these controls. */
internal class SmartImportNativeChecks(private val runner: Instrumentation) {
    fun run(scenario: String): Bundle {
        check(BuildConfig.DEBUG && BuildConfig.SMART_IMPORT_ENABLED)
        check(Build.HARDWARE in listOf("ranchu", "goldfish"))
        check(scenario in setOf("activity-recreation", "grant-revocation", "delayed-picker", "interrupted-lease"))
        val directory = File(runner.targetContext.cacheDir, "tdat-native")
        check(directory.mkdir())
        val requests = setOf("baseline", "pick", "recreate", "verify").associateWith { CountDownLatch(1) }
        val observer = object : FileObserver(directory, FileObserver.CREATE) {
            override fun onEvent(event: Int, path: String?) {
                requests[path]?.countDown()
            }
        }
        observer.startWatching()
        try {
            mark(directory, "ready")
            await(requests.getValue("baseline"), "baseline")
            val before = plannerCounts()
            check(before.values.all { it == 0L }) { "Expected an empty synthetic planner: $before" }
            mark(directory, "baseline-ready")
            if (scenario == "delayed-picker") {
                await(requests.getValue("pick"), "pick")
                runner.runOnMainSync {
                    val activity = checkNotNull(MainActivity.currentInstance)
                    activity.startActivityForResult(
                        Intent().setClassName("io.github.hik4.todorbit.test",
                            "io.github.hik4.todorbit.SmartImportFixtureActivity")
                            .putExtra("mode", "picker"),
                        SMART_IMPORT_PICKER,
                    )
                }
                mark(directory, "picker-started")
            }
            if (scenario != "grant-revocation") {
                await(requests.getValue("recreate"), "recreate")
                recreate(expectLease = scenario == "interrupted-lease")
                mark(directory, "recreated")
            }
            await(requests.getValue("verify"), "verify")
            val after = plannerCounts()
            check(after == before) { "Unexpected planner records: $after" }
            return Bundle().apply {
                putString("plannerCounts", after.entries.joinToString(",") { "${it.key}=${it.value}" })
                putString("nativeScenario", scenario)
                if (scenario == "interrupted-lease") putBoolean("restoredLeaseBundle", true)
            }
        } finally {
            observer.stopWatching()
        }
    }

    private fun await(latch: CountDownLatch, event: String) {
        check(latch.await(75, TimeUnit.SECONDS)) { "Timed out waiting for $event" }
    }

    private fun mark(directory: File, value: String) {
        File(directory, "state").writeText(value)
    }

    private fun plannerCounts(): Map<String, Long> {
        val file = File(runner.targetContext.filesDir, "TodoPilot/life_manager.sqlite")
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
