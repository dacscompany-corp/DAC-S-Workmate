package com.dacs.workmate.alerts

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.dacs.workmate.widget.TimeWidgetProvider
import com.dacs.workmate.widget.manilaIsoDate
import com.dacs.workmate.widget.widgetStateFor
import com.google.firebase.FirebaseApp
import com.google.firebase.installations.FirebaseInstallations
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** The Dart side's way in (lib/alerts/alerts_native.dart). */
class AlertsBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "apply" -> {
                val userId = call.argument<String>("userId")
                if (userId == null) return result.error("NO_USER", "userId is required", null)
                AlertStore(context).save(userId, remindersFrom(call.argument<List<Map<String, Any?>>>("reminders").orEmpty()))
                ReminderScheduler.scheduleNext(context)
                result.success(null)
            }
            "clear" -> {
                AlertStore(context).clear()
                ReminderScheduler.cancel(context)
                AlertNotifier(context).cancelAll()
                result.success(null)
            }
            "todayChanged" -> {
                val today = manilaIsoDate(System.currentTimeMillis())
                AlertNotifier(context).cancelOutdatedReminder(widgetStateFor(TimeWidgetProvider.readSnapshot(context), today))
                result.success(null)
            }
            "showTest" -> {
                AlertNotifier(context).showTest()
                result.success(null)
            }
            "register" -> register(result::success)
            else -> result.notImplemented()
        }
    }

    /**
     * This phone's Firebase address, answered once on the main thread. Null
     * (reminders only) with no Firebase in this build, no Google services, no
     * signal, or no answer in time.
     */
    private fun register(answer: (String?) -> Unit) {
        var answered = false
        fun once(address: String?) {
            if (answered) return
            answered = true
            answer(address)
        }
        if (FirebaseApp.getApps(context).isEmpty()) return once(null)
        Handler(Looper.getMainLooper()).postDelayed({ once(null) }, REGISTER_LIMIT_MS)
        FirebaseMessaging.getInstance().register()
            .continueWithTask { registered ->
                registered.exception?.let { throw it }
                FirebaseInstallations.getInstance().id
            }
            .addOnCompleteListener { task ->
                if (!task.isSuccessful) Log.w("WorkMateAlerts", "No Firebase address", task.exception)
                once(if (task.isSuccessful) task.result else null)
            }
    }

    private companion object {
        const val REGISTER_LIMIT_MS = 15_000L
    }
}
