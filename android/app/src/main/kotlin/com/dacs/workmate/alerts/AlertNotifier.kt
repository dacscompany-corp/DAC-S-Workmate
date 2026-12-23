package com.dacs.workmate.alerts

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.annotation.StringRes
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.dacs.workmate.MainActivity
import com.dacs.workmate.R
import com.dacs.workmate.widget.TimeDirection
import com.dacs.workmate.widget.TimeWidgetProvider
import com.dacs.workmate.widget.WidgetState

/** Everything WorkMate puts on the phone's notification screen. */
class AlertNotifier(private val context: Context) {
    private val manager = NotificationManagerCompat.from(context)

    fun showReminder(kind: ReminderKind) {
        val (title, text) = when (kind) {
            ReminderKind.IN1 -> R.string.alert_in1_title to R.string.alert_in1_text
            ReminderKind.IN2 -> R.string.alert_in2_title to R.string.alert_in2_text
            ReminderKind.OUT1 -> R.string.alert_out1_title to R.string.alert_out1_text
            ReminderKind.OUT2 -> R.string.alert_out2_title to R.string.alert_out2_text
        }
        val direction = when (kind) {
            ReminderKind.IN1, ReminderKind.IN2 -> TimeDirection.IN
            ReminderKind.OUT1, ReminderKind.OUT2 -> TimeDirection.OUT
        }
        // One id for all four: the second reminder replaces the first.
        show(
            null,
            REMINDER_ID,
            base(CHANNEL_TIME, context.getString(title), context.getString(text), flowIntent(direction))
                .addExtras(Bundle().apply { putString(EXTRA_KIND, kind.wire) })
        )
    }

    /** One alert per task or request: a newer one replaces it. */
    fun showNews(news: NewsAlert) = show(
        news.tag,
        NEWS_ID,
        base(CHANNEL_NEWS, news.title, news.body, openIntent(news)).setSilent(news.silent)
    )

    /** Today changed: a reminder still on screen goes once it no longer fits. */
    fun cancelOutdatedReminder(state: WidgetState) {
        val shown = manager.activeNotifications.firstOrNull { it.id == REMINDER_ID && it.tag == null } ?: return
        val wire = shown.notification.extras.getString(EXTRA_KIND)
        val kind = ReminderKind.entries.firstOrNull { it.wire == wire } ?: return
        if (reminderOutdated(kind, state)) cancelReminder()
    }

    fun cancelReminder() = manager.cancel(REMINDER_ID)

    fun showTest() = show(
        null,
        TEST_ID,
        base(CHANNEL_TIME, context.getString(R.string.alert_test_title), context.getString(R.string.alert_test_text), openApp())
    )

    /** Sign-out, or the switch turned off: nothing of this worker stays on a shared phone. */
    fun cancelAll() = manager.cancelAll()

    private fun base(channel: String, title: String, text: String, tap: PendingIntent) =
        NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_alert)
            .setColor(context.getColor(R.color.ic_launcher_background))
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(tap)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

    // Without the permission Android drops the alert; that is the worker's choice.
    @SuppressLint("MissingPermission")
    private fun show(tag: String?, id: Int, alert: NotificationCompat.Builder) {
        createChannels()
        if (manager.areNotificationsEnabled()) manager.notify(tag, id, alert.build())
    }

    /** Two kinds, so a worker can silence one and keep the other. */
    private fun createChannels() {
        fun channel(id: String, @StringRes name: Int) =
            NotificationChannelCompat.Builder(id, NotificationManagerCompat.IMPORTANCE_HIGH).setName(context.getString(name)).build()
        manager.createNotificationChannelsCompat(
            listOf(channel(CHANNEL_TIME, R.string.alert_channel_time), channel(CHANNEL_NEWS, R.string.alert_channel_news))
        )
    }

    /** Time In or Time Out, exactly as a widget tap opens it (MainActivity.takeTapFrom). */
    private fun flowIntent(direction: TimeDirection): PendingIntent = activity(
        REQUEST_FLOW + direction.ordinal,
        Intent(context, MainActivity::class.java)
            .setAction("com.dacs.workmate.action.REMINDER_${direction.name}")
            .putExtra(TimeWidgetProvider.EXTRA_START_FLOW, direction.name)
    )

    /** The action keeps two alerts' taps apart: Android ignores extras when it compares them. */
    private fun openIntent(news: NewsAlert): PendingIntent = activity(
        REQUEST_NEWS,
        Intent(context, MainActivity::class.java)
            .setAction("com.dacs.workmate.action.NEWS_${news.tag}")
            .putExtra(EXTRA_OPEN, news.open)
    )

    private fun openApp(): PendingIntent =
        activity(REQUEST_OPEN_APP, Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN))

    private fun activity(requestCode: Int, intent: Intent): PendingIntent = PendingIntent.getActivity(
        context,
        requestCode,
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    companion object {
        /** What a tapped news alert opens: "task:<id>", "request:<id>" or "work". */
        const val EXTRA_OPEN = "com.dacs.workmate.extra.OPEN"

        private const val CHANNEL_TIME = "time"
        private const val CHANNEL_NEWS = "news"
        private const val EXTRA_KIND = "com.dacs.workmate.extra.REMINDER_KIND"
        private const val REMINDER_ID = 1
        private const val TEST_ID = 2
        private const val NEWS_ID = 3

        /** The widget's own taps use 0 to 2 (TimeWidgetProvider.tapIntent). */
        private const val REQUEST_FLOW = 10
        private const val REQUEST_OPEN_APP = 20
        private const val REQUEST_NEWS = 30
    }
}
