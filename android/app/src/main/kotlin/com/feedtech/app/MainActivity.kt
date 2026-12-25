package com.feedtech.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The channel phone notifications arrive on (functions/push-payload.js sends channelId "feedtech").
        // High importance shows them at the top of the screen with a sound.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("feedtech", "تنبيهات فيد تك", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "العروض والطلبيات وطلبات الأسعار"
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    // Opening the app clears its notifications: they are in its own list, and the next account to sign in on this
    // phone must not see them.
    override fun onResume() {
        super.onResume()
        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).cancelAll()
    }
}
