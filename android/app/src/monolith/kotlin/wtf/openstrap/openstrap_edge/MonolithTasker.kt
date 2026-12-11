// SPDX-License-Identifier: AGPL-3.0-only
// N6: the opt-in Tasker action "Monolith: get metrics", hand-rolled on the
// Locale/Tasker plugin protocol (ADR 0006: no plugin library, so no foreground
// service, no extra permission, and nothing exported while the feed is off).
//
// Opt-in: the edit activity-alias and the fire receiver ship disabled
// (android/app/src/monolith/AndroidManifest.xml). Tasker can't list or call the
// action until the switch in Monolith settings enables both components.
// Values go back only to the caller: in the ordered broadcast's result extras,
// or through the explicit completion intent Tasker passes. Never an implicit
// broadcast (edge's privacy rule for scores).
package wtf.openstrap.openstrap_edge

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import es.antonborri.home_widget.HomeWidgetPlugin

object MonolithTasker {
    // Locale/Tasker plugin protocol constants (Tasker's public plugin docs).
    const val EXTRA_BUNDLE = "com.twofortyfouram.locale.intent.extra.BUNDLE"
    const val EXTRA_BLURB = "com.twofortyfouram.locale.intent.extra.BLURB"
    const val EXTRA_RELEVANT_VARIABLES = "net.dinglisch.android.tasker.RELEVANT_VARIABLES"
    const val EXTRA_REQUESTED_TIMEOUT = "net.dinglisch.android.tasker.extras.REQUESTED_TIMEOUT"
    const val EXTRA_VARIABLES = "net.dinglisch.android.tasker.extras.VARIABLES"
    const val EXTRA_COMPLETION_INTENT = "net.dinglisch.android.tasker.extras.COMPLETION_INTENT"
    const val EXTRA_RESULT_CODE = "net.dinglisch.android.tasker.extras.RESULT_CODE"
    const val RESULT_CODE_OK = -1

    /** Marks a bundle as ours; bumps if the action ever grows inputs. */
    const val BUNDLE_VERSION_KEY = "dev.monolith_v2.strap.tasker.VERSION"
    const val BUNDLE_VERSION = 1

    /** Tasker waits this long for the non-ordered (completion intent) path. */
    const val TIMEOUT_MS = 5_000

    private const val EDIT_ALIAS = "dev.monolith_v2.strap.TaskerGetMetrics"
    private val RECEIVER = TaskerFireReceiver::class.java.name

    private fun components(ctx: Context) = listOf(
        ComponentName(ctx.packageName, EDIT_ALIAS),
        ComponentName(ctx.packageName, RECEIVER),
    )

    fun isEnabled(ctx: Context): Boolean = components(ctx).all {
        ctx.packageManager.getComponentEnabledSetting(it) ==
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    }

    fun setEnabled(ctx: Context, on: Boolean) {
        val state = if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        else PackageManager.COMPONENT_ENABLED_STATE_DEFAULT // manifest default: off
        for (c in components(ctx)) {
            ctx.packageManager.setComponentEnabledSetting(c, state, PackageManager.DONT_KILL_APP)
        }
    }

    /** Today's variables, read from SharedPreferences only (works cold). */
    fun read(ctx: Context): Map<String, String> {
        val snapshot = HomeWidgetPlugin.getData(ctx).all
        val last = MonolithChannels.lastSyncCompleteMs(ctx)
        return MetricsFeed.variables(snapshot, last, System.currentTimeMillis())
    }

    fun bundleOf(vars: Map<String, String>): Bundle = Bundle().apply {
        for ((k, v) in vars) putString("%$k", v)
    }
}

/**
 * Tasker's action edit screen. There is nothing to configure, so it returns the
 * action at once. Reached only through the disabled-by-default activity-alias.
 */
class TaskerEditActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val result = Intent()
            .putExtra(MonolithTasker.EXTRA_BUNDLE, Bundle().apply {
                putInt(MonolithTasker.BUNDLE_VERSION_KEY, MonolithTasker.BUNDLE_VERSION)
            })
            .putExtra(MonolithTasker.EXTRA_BLURB, "Today's scores as %mono_* variables")
            .putExtra(MonolithTasker.EXTRA_RELEVANT_VARIABLES, MetricsFeed.relevantVariables())
            .putExtra(MonolithTasker.EXTRA_REQUESTED_TIMEOUT, MonolithTasker.TIMEOUT_MS)
        setResult(RESULT_OK, result)
        finish()
    }
}

/**
 * FIRE_SETTING: answers with the variables. Reads two small prefs files, so it
 * finishes inside onReceive. Disabled in the manifest until the user opts in.
 */
class TaskerFireReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val vars = try {
            MonolithTasker.bundleOf(MonolithTasker.read(context))
        } catch (_: Exception) {
            null
        }
        val code = if (vars == null) 2 /* RESULT_CODE_FAILED */ else MonolithTasker.RESULT_CODE_OK
        if (isOrderedBroadcast) {
            // Synchronous path: Tasker reads the result straight off the broadcast.
            resultCode = code
            if (vars != null) getResultExtras(true).putBundle(MonolithTasker.EXTRA_VARIABLES, vars)
            return
        }
        // Asynchronous path: Tasker's completion intent. Only if it is explicit,
        // so scores can never go out as an implicit broadcast.
        val uri = intent.getStringExtra(MonolithTasker.EXTRA_COMPLETION_INTENT) ?: return
        try {
            val done = Intent.parseUri(uri, Intent.URI_INTENT_SCHEME)
            if (done.component == null && done.`package` == null) return
            done.putExtra(MonolithTasker.EXTRA_RESULT_CODE, code)
            if (vars != null) done.putExtra(MonolithTasker.EXTRA_VARIABLES, vars)
            context.sendBroadcast(done)
        } catch (_: Exception) {
        }
    }
}
