package com.dacs.workmate.alerts

import com.dacs.workmate.widget.MANILA_OFFSET_MS

/*
 * Which news message may show, pure on purpose like ReminderRules.kt. The
 * message is what wm-alerts sends (Dacs Web, fcm.mjs messageFor).
 */

/** [tag] is the task or request: a newer alert about it replaces the older one. */
data class NewsAlert(val title: String, val body: String, val open: String, val tag: String, val silent: Boolean)

/**
 * Null shows nothing. Site phones are shared, and a sign-out with no signal
 * never reached the server: only the signed-in worker's own news may show.
 */
fun newsFrom(data: Map<String, String>, signedInAs: String?, now: Long): NewsAlert? {
    if (signedInAs == null || data["user"] != signedInAs) return null
    val title = data["title"].orEmpty()
    if (title.isBlank()) return null
    // The server sends from 7 AM to 7 PM; a phone that was offline gets it later.
    val hour = (now + MANILA_OFFSET_MS) / (60 * 60 * 1000) % 24
    return NewsAlert(title, data["body"].orEmpty(), data["open"].orEmpty(), data["tag"].orEmpty(), silent = hour !in 7..18)
}
