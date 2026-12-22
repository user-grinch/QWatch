package com.grinch.qwatch

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log

/**
 * Keeps QWatch's process (and the Flutter engine holding the BLE link) alive while the app is in
 * the background, so syncs and face uploads are not cut off by the system.
 *
 * Started by Dart over `com.grinch.qwatch/link` when a watch connects and stopped when it
 * disconnects. The notification's Disconnect action asks Dart to drop the link; if no engine is
 * listening, the service just stops. Swiping the app away ends the service too, because the
 * engine (and with it the connection) dies with the task.
 */
class WatchLinkService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_DISCONNECT -> {
                val handled = disconnectRequestListener?.invoke() == true
                if (!handled) stopSelfSafely()
                return START_NOT_STICKY
            }
        }
        val name = intent?.getStringExtra(EXTRA_NAME)?.takeIf { it.isNotBlank() } ?: "watch"
        try {
            val notification = buildNotification(name)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (t: Throwable) {
            // e.g. ForegroundServiceStartNotAllowedException when started from the background.
            Log.w(TAG, "Could not enter foreground: ${t.javaClass.simpleName}")
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelfSafely()
        super.onTaskRemoved(rootIntent)
    }

    private fun stopSelfSafely() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun buildNotification(name: String): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Watch connection", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shown while QWatch keeps your watch connected in the background"
                    setShowBadge(false)
                }
            )
        }
        val immutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or immutable
        )
        val disconnect = PendingIntent.getService(
            this, 1,
            Intent(this, WatchLinkService::class.java).setAction(ACTION_DISCONNECT),
            PendingIntent.FLAG_UPDATE_CURRENT or immutable
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Connected to $name")
            .setContentText("Keeping the link open for syncs and uploads")
            .setContentIntent(open)
            .setOngoing(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .addAction(Notification.Action.Builder(null, "Disconnect", disconnect).build())
            .build()
    }

    companion object {
        private const val TAG = "QWatchLink"
        private const val CHANNEL_ID = "watch_link"
        private const val NOTIFICATION_ID = 4107
        private const val EXTRA_NAME = "name"
        private const val ACTION_DISCONNECT = "com.grinch.qwatch.link.DISCONNECT"

        /** Set by [MainActivity] while its engine is alive; returns true when Dart took the request. */
        @Volatile
        var disconnectRequestListener: (() -> Boolean)? = null

        fun start(context: Context, name: String?): Boolean = try {
            val intent = Intent(context, WatchLinkService::class.java).putExtra(EXTRA_NAME, name)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
            else context.startService(intent)
            true
        } catch (t: Throwable) {
            Log.w(TAG, "Could not start link service: ${t.javaClass.simpleName}")
            false
        }

        fun stop(context: Context) {
            runCatching { context.stopService(Intent(context, WatchLinkService::class.java)) }
        }
    }
}
