package io.github.cnhynerodiskard.privatium

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder

/**
 * Keeps the app running off screen until the journal is locked.
 *
 * Without it, some phones freeze the app a few seconds after it leaves the screen, and hold
 * its alarm back until it is opened again. The key would stay in memory all that time.
 *
 * Android wants such a service to have a notification. From Android 13 on nobody sees it,
 * because the app never asks to be allowed to show any.
 */
class LockService : Service() {
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Android crashes an app that asks for this service and then doesn't call this, so it
        // comes first, even if the app is back on screen by now.
        startForeground(1, notification())
        running = true
        if (!wanted) stopSelf(startId)
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        running = false
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun notification(): Notification {
        val channel =
            NotificationChannel(CHANNEL, "Auto-lock", NotificationManager.IMPORTANCE_LOW)
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setContentTitle("Locking soon")
            .setContentIntent(open)
            .setVisibility(Notification.VISIBILITY_SECRET)
            .build()
    }

    companion object {
        private const val CHANNEL = "auto_lock"

        // All of this runs on the main thread, so these can't change halfway.
        private var wanted = false
        private var running = false

        fun start(context: Context) {
            wanted = true
            try {
                context.startForegroundService(Intent(context, LockService::class.java))
            } catch (_: IllegalStateException) {
                // Android found it too late to start one. There is still the alarm.
            }
        }

        fun stop(context: Context) {
            wanted = false
            // One that is still starting stops itself.
            if (running) context.stopService(Intent(context, LockService::class.java))
        }
    }
}
