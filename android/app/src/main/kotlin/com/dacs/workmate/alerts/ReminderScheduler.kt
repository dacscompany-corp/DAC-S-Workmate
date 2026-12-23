package com.dacs.workmate.alerts

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/** One alarm at a time, for the next reminder of the plan. */
object ReminderScheduler {
    const val ACTION_REMIND = "com.dacs.workmate.action.REMIND"

    fun scheduleNext(context: Context) {
        val store = AlertStore(context)
        val next = if (store.userId == null) null else nextReminder(store.plan, System.currentTimeMillis())
        if (next == null) return cancel(context)
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val pending = pendingAlarm(context)
        // An ordinary alarm can come an hour late on Android 12 and newer: too
        // late for "Time In now". Without the right to be exact, late beats never.
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
        try {
            if (exact) return alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pending)
        } catch (e: SecurityException) {
            // Taken away between the question and the alarm.
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pending)
    }

    fun cancel(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(pendingAlarm(context))
    }

    private fun pendingAlarm(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_REMIND),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )
}
