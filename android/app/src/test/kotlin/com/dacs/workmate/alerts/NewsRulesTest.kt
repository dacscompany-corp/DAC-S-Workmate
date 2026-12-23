package com.dacs.workmate.alerts

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NewsRulesTest {

    /** An instant on Wednesday 23 December 2026 in Manila. */
    private fun at(clock: String) = Instant.parse("2026-12-23T$clock:00+08:00").toEpochMilli()

    private val message = mapOf(
        "user" to "u1", "title" to "New task", "body" to "Wall prep", "open" to "task:t1", "tag" to "task:t1"
    )

    @Test
    fun `for the signed-in worker, with everything the server sent`() {
        assertEquals(
            NewsAlert(title = "New task", body = "Wall prep", open = "task:t1", tag = "task:t1", silent = false),
            newsFrom(message, signedInAs = "u1", now = at("10:00"))
        )
    }

    // Review Focus 3: a phone that changed hands with no signal at sign-out.
    @Test
    fun `another worker's news never shows`() {
        assertNull(newsFrom(message, signedInAs = "u2", now = at("10:00")))
        assertNull(newsFrom(message - "user", signedInAs = "u2", now = at("10:00")))
    }

    @Test
    fun `signed out shows nothing, even for a message that names nobody`() {
        assertNull(newsFrom(message, signedInAs = null, now = at("10:00")))
        assertNull(newsFrom(message - "user", signedInAs = null, now = at("10:00")))
    }

    @Test
    fun `no title, no alert`() {
        assertNull(newsFrom(message + ("title" to " "), signedInAs = "u1", now = at("10:00")))
        assertNull(newsFrom(message - "title", signedInAs = "u1", now = at("10:00")))
    }

    @Test
    fun `a missing second line or target still shows the title`() {
        assertEquals(
            NewsAlert(title = "New task", body = "", open = "", tag = "", silent = false),
            newsFrom(mapOf("user" to "u1", "title" to "New task"), signedInAs = "u1", now = at("10:00"))
        )
    }

    @Test
    fun `sound from 7 AM to 7 PM only`() {
        fun silentAt(clock: String) = newsFrom(message, signedInAs = "u1", now = at(clock))!!.silent
        assertFalse(silentAt("07:00"))
        assertFalse(silentAt("18:59"))
        assertTrue(silentAt("19:00"))
        assertTrue(silentAt("06:59"))
        assertTrue(silentAt("00:30"))
    }
}
