// SPDX-License-Identifier: AGPL-3.0-only
// Local diagnostics (soak and crash triage). Everything stays on the phone in
// the app's external files dir, <files>/monolith/diag/, which `adb pull` can
// read on a release build (monolith/scripts/soak-pull.sh) and Settings >
// Monolith > Diagnostics zips into the backup folder. No network.
//   crash.jsonl  Dart errors (lib/monolith/diag/crash_log.dart) and JVM crashes
//   exits.jsonl  why the process died last time (ApplicationExitInfo, API 30+)
//   drains.log   "<epoch ms>\t<local time>" per SYNC_COMPLETE
// A file named "off" in that folder stops all writing (the settings switch).
// Dart side and record format: lib/monolith/diag/crash_log.dart.
package wtf.openstrap.openstrap_edge

import android.annotation.TargetApi
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object MonolithDiag {
    private const val PREFS = "monolith"
    private const val KEY_LAST_EXIT = "diag_last_exit_ms"
    private const val MAX_BYTES = 1L shl 20 // per file; the oldest half is dropped past this
    private const val TRACE_BYTES = 64 * 1024

    @Volatile
    private var installed = false

    fun dir(ctx: Context): File? =
        ctx.getExternalFilesDir(null)?.let { File(it, "monolith/diag") }

    private fun enabled(d: File) = !File(d, "off").exists()

    /** Once per process: JVM crash handler, then last run's exit reasons. Never throws. */
    fun install(ctx: Context) {
        if (installed) return
        installed = true
        val app = ctx.applicationContext
        try {
            val prior = Thread.getDefaultUncaughtExceptionHandler()
            Thread.setDefaultUncaughtExceptionHandler { t, e ->
                try {
                    record(app, "crash.jsonl", JSONObject()
                        .put("source", "jvm")
                        .put("thread", t.name)
                        .put("error", e.toString())
                        .put("stack", e.stackTraceToString().take(16 * 1024)))
                } catch (_: Throwable) {
                }
                prior?.uncaughtException(t, e)
            }
        } catch (_: Throwable) {
        }
        Thread { try { captureExits(app) } catch (_: Throwable) {} }.start()
    }

    /** N5 drain diary for the soak script. Called from the SYNC_COMPLETE receiver. */
    fun recordDrain(ctx: Context, atMs: Long) {
        try {
            val d = dir(ctx) ?: return
            if (!enabled(d)) return
            d.mkdirs()
            val local = SimpleDateFormat("yyyy-MM-dd HH:mm:ss Z", Locale.US).format(Date(atMs))
            append(File(d, "drains.log"), "$atMs\t$local\n")
        } catch (_: Throwable) {
        }
    }

    private fun captureExits(app: Context) {
        if (Build.VERSION.SDK_INT >= 30) captureExits30(app)
    }

    @TargetApi(30)
    private fun captureExits30(app: Context) {
        val d = dir(app) ?: return
        if (!enabled(d)) return
        val am = app.getSystemService(ActivityManager::class.java) ?: return
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val since = prefs.getLong(KEY_LAST_EXIT, 0L)
        val infos = am.getHistoricalProcessExitReasons(app.packageName, 0, 16)
            .filter { it.timestamp > since }
            .sortedBy { it.timestamp }
        if (infos.isEmpty()) return
        for (i in infos) {
            val o = JSONObject()
                .put("t", i.timestamp)
                .put("reason", reasonName(i.reason))
                .put("status", i.status)
                .put("importance", i.importance)
                .put("pss_kb", i.pss)
                .put("rss_kb", i.rss)
                .put("description", i.description ?: JSONObject.NULL)
                .put("process", i.processName)
            if (i.reason == ApplicationExitInfo.REASON_ANR ||
                i.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) {
                try {
                    i.traceInputStream?.use { s ->
                        val buf = ByteArray(TRACE_BYTES)
                        val n = s.read(buf)
                        if (n > 0) o.put("trace", String(buf, 0, n))
                    }
                } catch (_: Throwable) {
                }
            }
            record(app, "exits.jsonl", o, at = i.timestamp)
        }
        prefs.edit().putLong(KEY_LAST_EXIT, infos.last().timestamp).apply()
    }

    @TargetApi(30)
    private fun reasonName(r: Int): String = when (r) {
        ApplicationExitInfo.REASON_EXIT_SELF -> "exit_self"
        ApplicationExitInfo.REASON_SIGNALED -> "signaled"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "low_memory"
        ApplicationExitInfo.REASON_CRASH -> "crash"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "crash_native"
        ApplicationExitInfo.REASON_ANR -> "anr"
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "init_failure"
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "permission_change"
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "excessive_resource_usage"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "user_requested"
        ApplicationExitInfo.REASON_USER_STOPPED -> "user_stopped"
        ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "dependency_died"
        ApplicationExitInfo.REASON_OTHER -> "other"
        else -> "unknown_$r"
    }

    private fun record(ctx: Context, file: String, o: JSONObject, at: Long = System.currentTimeMillis()) {
        val d = dir(ctx) ?: return
        if (!enabled(d)) return
        d.mkdirs()
        if (!o.has("t")) o.put("t", at)
        o.put("local", SimpleDateFormat("yyyy-MM-dd HH:mm:ss Z", Locale.US).format(Date(at)))
        append(File(d, file), o.toString() + "\n")
    }

    @Synchronized
    private fun append(f: File, line: String) {
        if (f.length() > MAX_BYTES) {
            val lines = f.readLines()
            f.writeText(lines.drop(lines.size / 2).joinToString("\n", postfix = "\n"))
        }
        f.appendText(line)
    }
}
