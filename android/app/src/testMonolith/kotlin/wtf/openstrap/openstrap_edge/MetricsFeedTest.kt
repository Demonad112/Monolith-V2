// SPDX-License-Identifier: AGPL-3.0-only
// N6: widget snapshot -> Tasker variables. Run with
// ./gradlew :app:testMonolithReleaseUnitTest (from android/).
package wtf.openstrap.openstrap_edge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.ZoneId

class MetricsFeedTest {
    private val now = 1_765_000_000_000L // fixed clock
    private val nowSec = now / 1000
    private val zone = ZoneId.of("America/Edmonton")

    /** A full, fresh snapshot shaped as home_widget stores it. */
    private fun full(): MutableMap<String, Any?> = mutableMapOf(
        "has_data" to true,
        "updated_at" to (nowSec - 600).toInt(),
        "readiness" to 72,
        "strain" to 11.46.toRawBits(), // Dart doubles land as raw long bits
        "sleep_min" to 452,
        "hrv" to 61,
        "rhr" to 48,
        "batt_pct" to 83,
        "batt_at" to (nowSec - 60).toInt(),
        "vitals_only" to false,
    )

    private fun vars(m: Map<String, Any?>, last: Long? = now - 30 * 60_000L) =
        MetricsFeed.variables(m, last, now, zone)

    @Test
    fun fullSnapshotMapsEveryMetricOk() {
        val v = vars(full())
        assertEquals("72", v["mono_recovery"])
        assertEquals("11.5", v["mono_strain"])
        assertEquals("7.53", v["mono_sleep_hours"])
        assertEquals("61", v["mono_rmssd"])
        assertEquals("48", v["mono_rhr"])
        assertEquals("83", v["mono_strap_battery"])
        assertEquals("30", v["mono_last_sync_age_min"])
        assertTrue(v["mono_last_sync"]!!.matches(Regex("""\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d-0[67]:00""")))
        for (m in MetricsFeed.METRICS) {
            assertEquals(m, "ok", v["mono_${m}_status"])
            assertEquals(m, "", v["mono_${m}_reason"])
        }
    }

    @Test
    fun everyVariableIsAlwaysPresent() {
        for (snap in listOf(full(), mutableMapOf<String, Any?>())) {
            val v = vars(snap, null)
            assertEquals(MetricsFeed.VARIABLES.toSet(), v.keys)
        }
    }

    @Test
    fun absentIsEmptyWithReasonNeverZero() {
        val m = full().apply {
            this["readiness"] = -1
            this["ring_recovery_why"] = "Not enough sleep recorded."
            this["strain"] = (-1.0).toRawBits()
            this["sleep_min"] = -1
            this["hrv"] = -1
            this["rhr"] = -1
            this["batt_pct"] = -1
        }
        val v = vars(m, null)
        for (metric in MetricsFeed.METRICS) {
            assertEquals(metric, "", v["mono_$metric"])
            assertEquals(metric, "absent", v["mono_${metric}_status"])
            assertTrue(metric, v["mono_${metric}_reason"]!!.isNotBlank())
            assertFalse(metric, v["mono_$metric"] == "0")
        }
        assertEquals("Not enough sleep recorded.", v["mono_recovery_reason"])
    }

    @Test
    fun zeroIsARealValue() {
        val m = full().apply { this["strain"] = 0.0.toRawBits(); this["readiness"] = 0 }
        val v = vars(m)
        assertEquals("0.0", v["mono_strain"])
        assertEquals("ok", v["mono_strain_status"])
        assertEquals("0", v["mono_recovery"])
    }

    @Test
    fun noSnapshotGatesEveryScore() {
        val v = vars(emptyMap())
        for (m in listOf("recovery", "strain", "sleep_hours", "rmssd", "rhr")) {
            assertEquals("absent", v["mono_${m}_status"])
            assertTrue(v["mono_${m}_reason"]!!.startsWith("No scores yet"))
        }
    }

    @Test
    fun wipedOrStaleSnapshotGatesScores() {
        val wiped = full().apply { this["has_data"] = false }
        assertTrue(vars(wiped)["mono_recovery_reason"]!!.startsWith("No recent data"))
        val stale = full().apply { this["updated_at"] = (nowSec - MetricsFeed.STALE_AFTER_SEC).toInt() }
        val v = vars(stale)
        assertEquals("", v["mono_recovery"])
        assertTrue(v["mono_rhr_reason"]!!.startsWith("No recent data"))
        // Battery and last sync have their own sources and ages.
        assertEquals("ok", v["mono_strap_battery_status"])
        assertEquals("ok", v["mono_last_sync_status"])
    }

    @Test
    fun unknownUpdatedAtIsNotStale() {
        val m = full().apply { remove("updated_at") }
        assertEquals("72", vars(m)["mono_recovery"])
    }

    @Test
    fun vitalsOnlyHidesRecoveryAndStrainOnly() {
        val m = full().apply { this["vitals_only"] = true; this["readiness"] = -1 }
        val v = vars(m)
        assertEquals(MetricsFeed.VITALS_ONLY, v["mono_recovery_reason"])
        assertEquals(MetricsFeed.VITALS_ONLY, v["mono_strain_reason"])
        assertEquals("ok", v["mono_rhr_status"])
    }

    @Test
    fun calibratingRingGivesProgressAsReason() {
        val m = full().apply {
            this["hrv"] = -1
            this["ring_hrv_state"] = 1
            this["ring_hrv_sub"] = "3 of 4 nights"
        }
        assertEquals("Calibrating: 3 of 4 nights.", vars(m)["mono_rmssd_reason"])
    }

    @Test
    fun heldOverNightUsesOvernightReason() {
        val m = full().apply {
            this["sleep_min"] = -1
            this["overnight_why"] = "Nothing from last night has reached the app yet."
        }
        assertEquals("Nothing from last night has reached the app yet.", vars(m)["mono_sleep_hours_reason"])
    }

    @Test
    fun staleBatteryIsAbsent() {
        val m = full().apply { this["batt_at"] = (nowSec - MetricsFeed.STALE_AFTER_SEC - 1).toInt() }
        val v = vars(m)
        assertEquals("", v["mono_strap_battery"])
        assertEquals("absent", v["mono_strap_battery_status"])
    }

    @Test
    fun syncInTheFutureHasNoAge() {
        val v = vars(full(), now + 120_000)
        assertEquals("ok", v["mono_last_sync_status"])
        assertEquals("absent", v["mono_last_sync_age_min_status"])
    }

    @Test
    fun typeDriftNeverThrows() {
        val m = full().apply { this["readiness"] = "72"; this["strain"] = "x"; this["sleep_min"] = 452L }
        val v = vars(m)
        assertEquals("absent", v["mono_recovery_status"])
        assertEquals("absent", v["mono_strain_status"])
        assertEquals("7.53", v["mono_sleep_hours"])
    }

    @Test
    fun relevantVariablesNameEveryOutput() {
        val names = MetricsFeed.relevantVariables().map { it.substringBefore('\n') }
        assertEquals(MetricsFeed.VARIABLES.map { "%$it" }, names)
        // Tasker: lower case (local), no leading or trailing underscore.
        val valid = Regex("%[a-z][a-z0-9_]+[a-z0-9]")
        names.forEach { assertTrue(it, valid.matches(it)) }
    }
}
