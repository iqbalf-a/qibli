package com.example.qibli

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

internal fun adhanResource(key: String?): Int? = when (key) {
    "madinah" -> R.raw.adhan_madinah
    "makkah" -> R.raw.adhan_makkah
    "egypt" -> R.raw.adhan_egypt
    "abdul_basit" -> R.raw.adhan_abdul_basit
    "aqsa" -> R.raw.adhan_aqsa
    else -> null
}

/** Own the audio independently of SystemUI clearing notification effects. */
class AdhanService : Service() {
    private var player: MediaPlayer? = null
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private val focus = AudioManager.OnAudioFocusChangeListener { change ->
        if (change == AudioManager.AUDIOFOCUS_LOSS) stopSelf()
    }

    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != PLAY) {
            stopSelf()
            return START_NOT_STICKY
        }
        val title = intent.getStringExtra("title") ?: "Prayer"
        val stop = PendingIntent.getService(
            this, 0, Intent(this, AdhanService::class.java).setAction(STOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = builder(this, title)
            .setContentText("It's time for $title prayer")
            .setOngoing(true)
            .setDeleteIntent(stop)
            .addAction(android.R.drawable.ic_media_pause, "Stop", stop)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
        try {
            startForeground(NOTIFICATION_ID, notification)
            releasePlayer()
            startPlayer(adhanResource(intent.getStringExtra("sound")) ?: R.raw.adhan_madinah)
        } catch (error: RuntimeException) {
            Log.e("AdhanService", "Cannot start adhan", error)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    @Suppress("DEPRECATION")
    private fun startPlayer(resource: Int) {
        // Preserve the notification volume and interruption policy. Only the
        // playback owner changes, not the user's choice of audio stream.
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        val instance = MediaPlayer.create(this, resource, attributes, AudioManager.AUDIO_SESSION_ID_GENERATE)
        if (instance == null) {
            stopSelf()
            return
        }
        player = instance
        instance.setOnCompletionListener { if (it === player) stopSelf() }
        instance.setOnErrorListener { failed, _, _ ->
            if (failed === player) stopSelf()
            true
        }
        instance.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
        val result = audio.requestAudioFocus(
            focus, AudioManager.STREAM_NOTIFICATION, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
        )
        if (result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) instance.start() else stopSelf()
    }

    @Suppress("DEPRECATION")
    private fun releasePlayer() {
        val current = player ?: return
        player = null
        current.release()
        audio.abandonAudioFocus(focus)
    }

    override fun onDestroy() {
        releasePlayer()
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    companion object {
        private const val PLAY = "com.example.qibli.PLAY_ADHAN"
        private const val STOP = "com.example.qibli.STOP_ADHAN"
        private const val CHANNEL = "prayer_adhan_playback"
        private const val NOTIFICATION_ID = 992

        private fun builder(context: Context, title: String) =
            NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_adhan)
                .setContentTitle(title)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setOnlyAlertOnce(true)
                .setSilent(true)

        fun play(context: Context, title: String, sound: String?) {
            val notifications = context.getSystemService(NotificationManager::class.java)
            // Don't play without a visible Stop control.
            if (!notifications.areNotificationsEnabled()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(CHANNEL, "Prayer Adhan", NotificationManager.IMPORTANCE_HIGH)
                channel.setSound(null, null)
                notifications.createNotificationChannel(channel)
                if (notifications.getNotificationChannel(CHANNEL).importance == NotificationManager.IMPORTANCE_NONE) return
            }
            val audio = context.getSystemService(AudioManager::class.java)
            if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL ||
                audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) == 0
            ) {
                notifications.notify(
                    NOTIFICATION_ID, builder(context, title)
                        .setContentText("It's time for $title prayer").setAutoCancel(true).build(),
                )
                return
            }
            val intent = Intent(context, AdhanService::class.java).setAction(PLAY)
                .putExtra("title", title).putExtra("sound", sound)
            try {
                ContextCompat.startForegroundService(context, intent)
            } catch (denied: IllegalStateException) {
                // Android 12+ may deny a background start from an inexact alarm.
                Log.w("AdhanService", "Automatic playback blocked", denied)
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                val tap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    PendingIntent.getForegroundService(context, 1, intent, flags)
                } else {
                    PendingIntent.getService(context, 1, intent, flags)
                }
                notifications.notify(
                    NOTIFICATION_ID, builder(context, title)
                        .setContentText("Tap to play adhan").setContentIntent(tap)
                        .setAutoCancel(true).build(),
                )
            }
        }
    }
}
