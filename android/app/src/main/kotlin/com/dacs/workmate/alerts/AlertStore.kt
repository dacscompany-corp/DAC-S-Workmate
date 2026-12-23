package com.dacs.workmate.alerts

import android.content.Context
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Whose alerts this phone shows, and the reminder plan the app last fetched. */
class AlertStore(context: Context) {
    private val prefs = context.getSharedPreferences("workmate_alerts", Context.MODE_PRIVATE)

    /** The signed-in worker with alerts on; null shows nothing at all. */
    val userId: String? get() = prefs.getString("user_id", null)

    val plan: List<Reminder>
        get() {
            val saved = prefs.getString("plan", null) ?: return emptyList()
            return try {
                val rows = JSONArray(saved)
                remindersFrom(List(rows.length()) { i ->
                    val row = rows.getJSONObject(i)
                    mapOf("kind" to row.optString("kind"), "at" to row.optLong("at"))
                })
            } catch (e: JSONException) {
                emptyList()
            }
        }

    /** The planned moment of the last reminder handled; see [dueReminder]. */
    var lastShownAt: Long
        get() = prefs.getLong("last_shown_at", 0)
        set(value) = prefs.edit().putLong("last_shown_at", value).apply()

    fun save(userId: String, plan: List<Reminder>) {
        val rows = JSONArray()
        plan.forEach { rows.put(JSONObject().put("kind", it.kind.wire).put("at", it.at)) }
        val edit = prefs.edit()
        // The next worker on a shared phone starts fresh.
        if (userId != this.userId) edit.remove("last_shown_at")
        edit.putString("user_id", userId).putString("plan", rows.toString()).apply()
    }

    fun clear() = prefs.edit().clear().apply()
}
