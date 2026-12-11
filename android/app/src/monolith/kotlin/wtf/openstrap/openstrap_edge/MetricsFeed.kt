// SPDX-License-Identifier: AGPL-3.0-only
// N6: today's metrics as Tasker variables, read from edge's widget snapshot.
//
// Pure Kotlin (no Android types) so the mapping is unit-tested on the JVM:
// android/app/src/testMonolith/.../MetricsFeedTest.kt.
//
// The source is the home_widget store edge's WidgetService.push() writes after
// every derive (lib/widget/widget_service.dart). It is a SharedPreferences
// file, so this works with the Flutter engine cold. Every metric comes out as
// three variables: the value, `_status` ("ok" or "absent") and `_reason`.
// Absent is an empty value plus a reason, never 0 (AGENTS.md: never fabricate
// a metric). Edge's sentinels are -1 for ints and -1.0 for doubles.
package wtf.openstrap.openstrap_edge

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

object MetricsFeed {
    const val PREFIX = "mono_"
    const val OK = "ok"
    const val ABSENT = "absent"

    /** Same age limit as edge's widgets (StrapWidgets.STALE_AFTER_SEC, 26 h). */
    const val STALE_AFTER_SEC = 26L * 3600

    /** Metric names, in output order. Each becomes %mono_<name>, _status, _reason. */
    val METRICS = listOf(
        "recovery", "strain", "sleep_hours", "rmssd", "rhr",
        "strap_battery", "last_sync", "last_sync_age_min",
    )

    /** Every variable name the action returns, without the leading %. */
    val VARIABLES: List<String> = METRICS.flatMap {
        listOf("$PREFIX$it", "$PREFIX${it}_status", "$PREFIX${it}_reason")
    }

    /** Label and description per metric, for Tasker's variable picker. */
    val LABELS = mapOf(
        "recovery" to ("Recovery" to "Today's recovery score, 0 to 100"),
        "strain" to ("Strain" to "Today's strain, one decimal"),
        "sleep_hours" to ("Sleep hours" to "Last night's time asleep in hours, two decimals"),
        "rmssd" to ("RMSSD" to "Last night's HRV (RMSSD) in ms"),
        "rhr" to ("Resting HR" to "Last night's resting heart rate in bpm"),
        "strap_battery" to ("Strap battery" to "Strap battery in percent"),
        "last_sync" to ("Last sync" to "Local time of the last complete strap sync, ISO 8601"),
        "last_sync_age_min" to ("Minutes since sync" to "Whole minutes since the last complete sync"),
    )

    /**
     * Maps the widget snapshot to Tasker variables (names without the %).
     *
     * [snapshot] is the home_widget prefs map (`prefs.all`). [lastSyncMs] is
     * the last SYNC_COMPLETE edge broadcast, recorded by MonolithChannels, or
     * null. [nowMs] and [zone] are injected so tests are deterministic.
     */
    fun variables(
        snapshot: Map<String, Any?>,
        lastSyncMs: Long?,
        nowMs: Long,
        zone: ZoneId = ZoneId.systemDefault(),
    ): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        fun ok(name: String, value: String) {
            out["$PREFIX$name"] = value
            out["$PREFIX${name}_status"] = OK
            out["$PREFIX${name}_reason"] = ""
        }
        fun absent(name: String, reason: String) {
            out["$PREFIX$name"] = ""
            out["$PREFIX${name}_status"] = ABSENT
            out["$PREFIX${name}_reason"] = reason
        }

        // Scores: only from a snapshot edge itself would still draw.
        val gate = scoreGate(snapshot, nowMs)
        val vitalsOnly = snapshot["vitals_only"] == true
        fun ring(key: String) = ringReason(snapshot, key)

        // Recovery: `readiness` int, -1 when absent or hidden.
        val readiness = readInt(snapshot, "readiness")
        when {
            gate != null -> absent("recovery", gate)
            vitalsOnly -> absent("recovery", VITALS_ONLY)
            readiness != null && readiness >= 0 -> ok("recovery", readiness.toString())
            else -> absent("recovery", ring("recovery"))
        }

        // Strain: `strain` double (raw long bits), -1.0 when absent.
        val strain = readDouble(snapshot, "strain")
        when {
            gate != null -> absent("strain", gate)
            vitalsOnly -> absent("strain", VITALS_ONLY)
            strain != null && strain >= 0.0 && strain.isFinite() ->
                ok("strain", String.format(Locale.ROOT, "%.1f", strain))
            else -> absent("strain", ring("strain"))
        }

        // Sleep: `sleep_min` int minutes, -1 when absent or held over.
        val sleepMin = readInt(snapshot, "sleep_min")
        when {
            gate != null -> absent("sleep_hours", gate)
            sleepMin != null && sleepMin >= 0 ->
                ok("sleep_hours", String.format(Locale.ROOT, "%.2f", sleepMin / 60.0))
            else -> absent("sleep_hours", ring("sleep"))
        }

        // HRV: `hrv` int ms (RMSSD), -1 when absent.
        val hrv = readInt(snapshot, "hrv")
        when {
            gate != null -> absent("rmssd", gate)
            hrv != null && hrv >= 0 -> ok("rmssd", hrv.toString())
            else -> absent("rmssd", ring("hrv"))
        }

        // Resting HR: `rhr` int bpm, -1 when absent.
        val rhr = readInt(snapshot, "rhr")
        when {
            gate != null -> absent("rhr", gate)
            rhr != null && rhr >= 0 -> ok("rhr", rhr.toString())
            else -> absent("rhr", ring("rhr"))
        }

        // Battery: its own snapshot (WidgetService.pushBattery), its own age.
        val batt = readInt(snapshot, "batt_pct")
        val battAt = readLong(snapshot, "batt_at")
        when {
            batt == null || batt < 0 -> absent("strap_battery", "The strap hasn't reported its battery yet.")
            battAt != null && battAt > 0 && nowMs / 1000 - battAt >= STALE_AFTER_SEC ->
                absent("strap_battery", "The last battery reading is over a day old.")
            else -> ok("strap_battery", batt.coerceIn(0, 100).toString())
        }

        // Last sync: edge's SYNC_COMPLETE, recorded natively.
        if (lastSyncMs == null || lastSyncMs <= 0) {
            val why = "No complete sync recorded since the Tasker feed was installed."
            absent("last_sync", why)
            absent("last_sync_age_min", why)
        } else {
            ok("last_sync", ISO.format(Instant.ofEpochMilli(lastSyncMs).atZone(zone)))
            val age = (nowMs - lastSyncMs) / 60_000
            if (age < 0) {
                absent("last_sync_age_min", "The phone clock is behind the last sync time.")
            } else {
                ok("last_sync_age_min", age.toString())
            }
        }
        return out
    }

    const val VITALS_ONLY = "Hidden: Vitals only is on in Settings."
    private const val NO_SNAPSHOT = "No scores yet: open Monolith once after a sync."
    private const val STALE = "No recent data: nothing has synced for over a day."
    private const val UNKNOWN = "Nothing recorded says why this is missing."

    private val ISO: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ssXXX", Locale.ROOT)

    /**
     * Null when scores may be read, else why not. Mirrors StrapWidgets.fresh:
     * `has_data` false means no snapshot (or a wiped one); an `updated_at` over
     * 26 h old is stale; an unknown `updated_at` is not a claim of staleness.
     */
    fun scoreGate(snapshot: Map<String, Any?>, nowMs: Long): String? {
        if (snapshot["has_data"] != true) {
            return if (snapshot.containsKey("has_data")) STALE else NO_SNAPSHOT
        }
        val at = readLong(snapshot, "updated_at") ?: 0L
        if (at > 0 && nowMs / 1000 - at >= STALE_AFTER_SEC) return STALE
        return null
    }

    /** The ring's own reason, as edge's widget shows it, else a fallback. */
    fun ringReason(snapshot: Map<String, Any?>, key: String): String {
        val why = (snapshot["ring_${key}_why"] as? String)?.trim().orEmpty()
        if (why.isNotEmpty()) return why
        // State 1 is calibrating: the reason is how far the baseline has got.
        if (readInt(snapshot, "ring_${key}_state") == 1) {
            val sub = (snapshot["ring_${key}_sub"] as? String)?.trim().orEmpty()
            return if (sub.isEmpty()) "Calibrating." else "Calibrating: $sub."
        }
        val held = (snapshot["overnight_why"] as? String)?.trim().orEmpty()
        if (held.isNotEmpty() && key != "strain") return held
        return UNKNOWN
    }

    // home_widget stores Dart ints as Int (or Long) and Dart doubles as raw long
    // bits (see StrapWidgets.readDouble). Coerce; never throw on a type drift.
    fun readInt(m: Map<String, Any?>, k: String): Int? = when (val v = m[k]) {
        is Int -> v
        is Long -> v.toInt()
        is Float -> v.toInt()
        else -> null
    }

    fun readLong(m: Map<String, Any?>, k: String): Long? = when (val v = m[k]) {
        is Long -> v
        is Int -> v.toLong()
        is Float -> v.toLong()
        else -> null
    }

    fun readDouble(m: Map<String, Any?>, k: String): Double? = when (val v = m[k]) {
        is Long -> Double.fromBits(v)
        is Float -> v.toDouble()
        is Int -> v.toDouble()
        is Double -> v
        else -> null
    }

    /** Tasker's relevant-variables list: "%name\nLabel\nDescription". */
    fun relevantVariables(): Array<String> = METRICS.flatMap { m ->
        val (label, desc) = LABELS.getValue(m)
        listOf(
            "%$PREFIX$m\n$label\n$desc. Empty when absent",
            "%$PREFIX${m}_status\n$label status\nok or absent",
            "%$PREFIX${m}_reason\n$label reason\nWhy the value is absent; empty when ok",
        )
    }.toTypedArray()
}
