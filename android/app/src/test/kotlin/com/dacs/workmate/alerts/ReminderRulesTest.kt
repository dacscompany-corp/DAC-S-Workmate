package com.dacs.workmate.alerts

import com.dacs.workmate.widget.WidgetState
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ReminderRulesTest {

    /** An instant on Wednesday 23 December 2026 (or another day) in Manila. */
    private fun at(clock: String, day: String = "2026-12-23") = Instant.parse("${day}T$clock:00+08:00").toEpochMilli()

    private val plan = listOf(
        Reminder(ReminderKind.IN1, at("08:50")),
        Reminder(ReminderKind.IN2, at("09:20")),
        Reminder(ReminderKind.OUT1, at("17:30")),
        Reminder(ReminderKind.OUT2, at("20:00")),
        Reminder(ReminderKind.IN1, at("08:50", "2026-12-24"))
    )

    @Test
    fun `on time shows R1`() {
        assertEquals(ReminderKind.IN1, dueReminder(plan, at("08:50"), 0)?.kind)
    }

    @Test
    fun `a late alarm shows only the newest`() {
        assertEquals(ReminderKind.IN2, dueReminder(plan, at("09:25"), 0)?.kind)
    }

    @Test
    fun `up to two hours late still shows, more than that shows nothing`() {
        assertEquals(ReminderKind.IN2, dueReminder(plan, at("11:20"), 0)?.kind)
        assertNull(dueReminder(plan, at("11:21"), 0))
    }

    @Test
    fun `yesterday's reminder never shows today`() {
        val late = listOf(Reminder(ReminderKind.OUT2, at("23:30")))
        assertEquals(ReminderKind.OUT2, dueReminder(late, at("23:59"), 0)?.kind)
        assertNull(dueReminder(late, at("00:10", "2026-12-24"), 0))
    }

    @Test
    fun `the clock moved back shows nothing twice`() {
        assertNull(dueReminder(plan, at("08:50"), at("09:20")))
        assertNull(dueReminder(plan, at("09:20"), at("09:20")))
        assertEquals(ReminderKind.OUT1, dueReminder(plan, at("17:30"), at("09:20"))?.kind)
    }

    @Test
    fun `a phone that ran days ahead reminds again once its date is fixed`() {
        val daysAhead = at("08:50", "2026-12-28")
        assertEquals(ReminderKind.IN1, dueReminder(plan, at("08:50"), daysAhead)?.kind)
    }

    @Test
    fun `next skips the past and is null at the end of the plan`() {
        assertEquals(ReminderKind.IN2, nextReminder(plan, at("08:50"))?.kind)
        assertEquals(at("08:50", "2026-12-24"), nextReminder(plan.reversed(), at("20:00"))?.at)
        assertNull(nextReminder(plan, at("08:50", "2026-12-24")))
        assertNull(nextReminder(emptyList(), 0))
    }

    @Test
    fun `time in reminders fit only a day with no time in`() {
        for (kind in listOf(ReminderKind.IN1, ReminderKind.IN2)) {
            assertTrue(reminderFits(kind, WidgetState.NotTimedIn()))
            for (state in listOf(WidgetState.Working(1), WidgetState.Complete(1, 2), WidgetState.Abandoned(), WidgetState.Unknown(), WidgetState.SignedOut)) {
                assertFalse("$kind $state", reminderFits(kind, state))
            }
        }
    }

    @Test
    fun `time out reminders fit only an open day`() {
        for (kind in listOf(ReminderKind.OUT1, ReminderKind.OUT2)) {
            assertTrue(reminderFits(kind, WidgetState.Working(1)))
            for (state in listOf(WidgetState.NotTimedIn(), WidgetState.Complete(1, 2), WidgetState.Abandoned(), WidgetState.Unknown(), WidgetState.SignedOut)) {
                assertFalse("$kind $state", reminderFits(kind, state))
            }
        }
    }

    @Test
    fun `a shown reminder goes once today no longer needs it, and stays while today is unknown`() {
        assertTrue(reminderOutdated(ReminderKind.IN1, WidgetState.Working(1)))
        assertTrue(reminderOutdated(ReminderKind.OUT1, WidgetState.Complete(1, 2)))
        assertTrue(reminderOutdated(ReminderKind.IN2, WidgetState.SignedOut))
        assertFalse(reminderOutdated(ReminderKind.IN1, WidgetState.NotTimedIn()))
        assertFalse(reminderOutdated(ReminderKind.OUT2, WidgetState.Working(1)))
        assertFalse(reminderOutdated(ReminderKind.IN1, WidgetState.Unknown()))
    }

    @Test
    fun `a kind this version does not know is skipped`() {
        assertEquals(
            listOf(Reminder(ReminderKind.OUT2, 5L), Reminder(ReminderKind.IN1, 7L)),
            remindersFrom(
                listOf(
                    mapOf("kind" to "out2", "at" to 5L),
                    mapOf("kind" to "lunch", "at" to 6L),
                    mapOf("kind" to "in1", "at" to 7),
                    mapOf("kind" to "in2"),
                    mapOf("at" to 8L)
                )
            )
        )
    }
}
