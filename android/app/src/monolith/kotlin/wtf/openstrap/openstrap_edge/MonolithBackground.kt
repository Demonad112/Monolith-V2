// SPDX-License-Identifier: AGPL-3.0-only
// N5: what One UI is doing to the app in the background, and the settings pages
// that fix it. Called from MonolithChannels ("monolith/native"); Dart side is
// lib/monolith/background/background_checks.dart.
//
// Battery-optimisation and background-restricted state come from edge's own
// openstrap/android_background channel (NativeChannels), so they are not
// repeated here. This file adds only what edge doesn't report: the standby
// bucket, the companion association count, whether notifications are allowed,
// and the drain history the last-drain warning reads.
package wtf.openstrap.openstrap_edge

import android.app.NotificationManager
import android.app.usage.UsageStatsManager
import android.companion.CompanionDeviceManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

object MonolithBackground {
    private const val PREFS = "monolith"
    private const val KEY_DRAINS = "drain_history_ms"

    /** Enough for several days of drains at edge's cadence; older ones are dropped. */
    private const val MAX_DRAINS = 400

    /** Handles [call] if it is one of ours; returns false otherwise. */
    fun handle(app: Context, call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "backgroundState" -> result.success(state(app))
            "openSettings" -> result.success(openSettings(app, call.argument<String>("target") ?: ""))
            "drainHistoryMs" -> result.success(drainHistory(app))
            else -> return false
        }
        return true
    }

    /**
     * Raw facts, each null when this OS can't report it: Dart decides what is
     * good or bad, and an unknown is never shown as a failure.
     */
    private fun state(app: Context): Map<String, Any?> = mapOf(
        "sdk" to Build.VERSION.SDK_INT,
        "manufacturer" to Build.MANUFACTURER.lowercase(),
        "standbyBucket" to standbyBucket(app),
        "associations" to associationCount(app),
        "notificationsEnabled" to notificationsEnabled(app),
    )

    private fun standbyBucket(app: Context): Int? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return null
        return try {
            (app.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager)
                ?.appStandbyBucket
        } catch (_: Exception) {
            null
        }
    }

    private fun associationCount(app: Context): Int? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        if (!app.packageManager.hasSystemFeature(PackageManager.FEATURE_COMPANION_DEVICE_SETUP)) {
            return null
        }
        return try {
            val dm = app.getSystemService(Context.COMPANION_DEVICE_SERVICE) as? CompanionDeviceManager
                ?: return null
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                dm.myAssociations.size
            } else {
                @Suppress("DEPRECATION")
                dm.associations.size
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun notificationsEnabled(app: Context): Boolean? = try {
        (app.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
            ?.areNotificationsEnabled()
    } catch (_: Exception) {
        null
    }

    /**
     * Opens a settings page for this app. Returns which page opened, or "none".
     * Samsung's Sleeping / Deep sleeping lists have no public intent, so
     * "app" (App info, where One UI puts Battery > Unrestricted) is the
     * documented fallback for every battery target.
     */
    private fun openSettings(app: Context, target: String): String {
        val pkg = app.packageName
        val candidates = mutableListOf<Pair<String, Intent>>()
        when (target) {
            "notifications" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                candidates += "notifications" to Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, pkg)
            }
            "batteryList" -> candidates += "batteryList" to
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
        }
        candidates += "app" to Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            .setData(Uri.parse("package:$pkg"))
        for ((name, intent) in candidates) {
            try {
                app.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return name
            } catch (_: Exception) {
            }
        }
        return "none"
    }

    /** Called from MonolithChannels' SYNC_COMPLETE receiver. */
    fun recordDrain(ctx: Context, atMs: Long) {
        MonolithDiag.recordDrain(ctx, atMs) // diag/drains.log for the soak pull
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val list = parse(prefs.getString(KEY_DRAINS, null)).toMutableList()
        list += atMs
        val kept = list.sorted().takeLast(MAX_DRAINS)
        prefs.edit().putString(KEY_DRAINS, kept.joinToString(",")).apply()
    }

    private fun drainHistory(app: Context): List<Long> =
        parse(app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_DRAINS, null))

    private fun parse(s: String?): List<Long> =
        s?.split(',')?.mapNotNull { it.trim().toLongOrNull() } ?: emptyList()
}
