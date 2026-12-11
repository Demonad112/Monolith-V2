// SPDX-License-Identifier: AGPL-3.0-only
// Monolith overlay platform channel ("monolith/native"). Lives in edge's Kotlin
// package so the one hook in EdgeApplication.ensureEngine needs no import.
// Dart side: lib/monolith/platform/monolith_channels.dart.
package wtf.openstrap.openstrap_edge

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

object MonolithChannels {
    const val CHANNEL = "monolith/native"

    /** Edge's own broadcast after every offload (NativeChannels EVENT_ACTION_PREFIX). */
    const val SYNC_COMPLETE = "wtf.openstrap.openstrap_edge.SYNC_COMPLETE"

    private const val PREFS = "monolith"
    private const val KEY_LAST_SYNC = "last_sync_complete_ms"

    @Volatile
    private var receiver: BroadcastReceiver? = null

    /** The channel of the newest engine; the one receiver always reports here. */
    @Volatile
    private var current: MethodChannel? = null

    fun register(engine: FlutterEngine, context: Context) {
        val app = context.applicationContext
        MonolithDiag.install(app) // crash log + exit reasons, once per process
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "isPackageInstalled" -> {
                        val pkg = call.argument<String>("package")
                        if (pkg.isNullOrBlank()) {
                            result.error("bad_args", "package is required", null)
                        } else {
                            result.success(isPackageInstalled(app, pkg))
                        }
                    }
                    "lastSyncCompleteMs" -> result.success(lastSyncCompleteMs(app))
                    // N6: the opt-in Tasker action (MonolithTasker.kt).
                    "taskerFeedEnabled" -> result.success(MonolithTasker.isEnabled(app))
                    "setTaskerFeed" -> {
                        MonolithTasker.setEnabled(app, call.argument<Boolean>("enabled") == true)
                        result.success(MonolithTasker.isEnabled(app))
                    }
                    else -> if (!MonolithBackground.handle(app, call, result)) {
                        result.notImplemented()
                    }
                }
            } catch (e: Exception) {
                result.error("monolith", e.message, null)
            }
        }
        current = channel
        listenForSync(app)
    }

    /** UTC epoch ms of the last SYNC_COMPLETE seen, or null if none. */
    fun lastSyncCompleteMs(context: Context): Long? {
        val v = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getLong(KEY_LAST_SYNC, -1L)
        return if (v < 0) null else v
    }

    fun isPackageInstalled(context: Context, pkg: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= 33) {
            context.packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(pkg, 0)
        }
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    /**
     * Records the time of edge's SYNC_COMPLETE broadcast and tells Dart. The
     * broadcast is implicit (sent with no package), so only a context-registered
     * receiver sees it; this one lives as long as the process, like the engine.
     * Not exported on API 33+: edge sends it from this same app, so no other app
     * needs to reach it (and none can use it to trigger an export pass).
     */
    private fun listenForSync(app: Context) {
        if (receiver != null) return
        val main = Handler(Looper.getMainLooper())
        val r = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context, intent: Intent) {
                val now = System.currentTimeMillis()
                ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                    .putLong(KEY_LAST_SYNC, now).apply()
                MonolithBackground.recordDrain(ctx, now) // N5: longest-gap history
                main.post {
                    try {
                        current?.invokeMethod("syncComplete", now)
                    } catch (_: Exception) {
                    }
                }
            }
        }
        val filter = IntentFilter(SYNC_COMPLETE)
        if (Build.VERSION.SDK_INT >= 33) {
            app.registerReceiver(r, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            app.registerReceiver(r, filter)
        }
        receiver = r
    }
}
