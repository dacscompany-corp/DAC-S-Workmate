package com.dacs.workmate.alerts

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * News from the office (wm-alerts), shown without starting Flutter, the
 * sign-in or the network. A new address from Google needs nothing here: the
 * app saves the current one each time it opens (AlertsController.refresh).
 */
class NewsService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val news = newsFrom(message.data, AlertStore(this).userId, System.currentTimeMillis()) ?: return
        AlertNotifier(this).showNews(news)
    }
}
