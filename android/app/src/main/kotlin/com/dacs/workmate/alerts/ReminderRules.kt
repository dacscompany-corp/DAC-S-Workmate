package com.dacs.workmate.alerts

import com.dacs.workmate.widget.WidgetState
import com.dacs.workmate.widget.manilaIsoDate

/*
 * When a Time In / Time Out reminder may show, pure on purpose like
 * widget/WidgetRules.kt: no Context, so every rule is settled by a JUnit test.
 * No java.time: minSdk 24 without desugaring.
 */

/** The four reminders. [wire] is the server's name for each (0147 al_me). */
enum class ReminderKind(val wire: String) { IN1("in1"), IN2("in2"), OUT1("out1"), OUT2("out2") }

/** One reminder of the plan; [at] is epoch ms. */
data class Reminder(val kind: ReminderKind, val at: Long)

/** A phone that was off or asleep: later than this, a reminder no longer helps. */
const val LATE_LIMIT_MS = 2L * 60 * 60 * 1000

/** The plan as Dart sends it. A kind a newer server adds, or a broken row, is skipped. */
fun remindersFrom(items: List<Map<String, Any?>>): List<Reminder> = items.mapNotNull { item ->
    val kind = ReminderKind.entries.firstOrNull { it.wire == item["kind"] }
    val at = (item["at"] as? Number)?.toLong()
    if (kind == null || at == null) null else Reminder(kind, at)
}

/** What the one alarm waits for. */
fun nextReminder(plan: List<Reminder>, now: Long): Reminder? = plan.filter { it.at > now }.minByOrNull { it.at }

/**
 * What an alarm that fires [now] should show: the newest reminder already due
 * today, so a late alarm shows one alert and not two. [lastShownAt] keeps a
 * clock moved back from showing the same reminder twice; one from another day
 * says nothing about today (a phone whose date was wrong, and is now fixed).
 */
fun dueReminder(plan: List<Reminder>, now: Long, lastShownAt: Long): Reminder? {
    val newest = plan.filter { it.at <= now }.maxByOrNull { it.at } ?: return null
    val today = manilaIsoDate(now)
    if (manilaIsoDate(newest.at) != today || now - newest.at > LATE_LIMIT_MS) return null
    val shownToday = manilaIsoDate(lastShownAt) == today && newest.at <= lastShownAt
    return if (shownToday) null else newest
}

/** Never "Time In now" to someone at work, and never a guess when today is unknown. */
fun reminderFits(kind: ReminderKind, state: WidgetState): Boolean = when (kind) {
    ReminderKind.IN1, ReminderKind.IN2 -> state is WidgetState.NotTimedIn
    ReminderKind.OUT1, ReminderKind.OUT2 -> state is WidgetState.Working
}

/** A reminder on screen that today has answered. An unreadable day answers nothing, so it stays. */
fun reminderOutdated(kind: ReminderKind, state: WidgetState): Boolean =
    state !is WidgetState.Unknown && !reminderFits(kind, state)
