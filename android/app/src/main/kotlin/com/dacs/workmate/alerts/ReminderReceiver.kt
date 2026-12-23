package com.dacs.workmate.alerts

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.dacs.workmate.widget.TimeWidgetProvider
import com.dacs.workmate.widget.manilaIsoDate
import com.dacs.workmate.widget.widgetStateFor

/**
 * The alarm, and the four system events that lose or shift alarms (restart, app
 * update, clock and time zone). Decides from what the phone already holds: no
 * Flutter engine, no network, so it is right with no signal.
 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            if (intent.action == ReminderScheduler.ACTION_REMIND) remind(context)
        } catch (e: Exception) {
            Log.w(TAG, "reminder failed", e)
        }
        // Always, even after a failure: one bad day must not end the reminders.
        try {
            ReminderScheduler.scheduleNext(context)
        } catch (e: Exception) {
            Log.w(TAG, "next reminder not set", e)
        }
    }

    private fun remind(context: Context) {
        val store = AlertStore(context)
        if (store.userId == null) return
        val now = System.currentTimeMillis()
        val due = dueReminder(store.plan, now, store.lastShownAt) ?: return
        // Handled whether it shows or not: it must not come back when the clock does.
        store.lastShownAt = due.at
        val state = widgetStateFor(TimeWidgetProvider.readSnapshot(context), manilaIsoDate(now))
        if (reminderFits(due.kind, state)) AlertNotifier(context).showReminder(due.kind)
    }

    private companion object {
        const val TAG = "WorkMateAlerts"
    }
}
