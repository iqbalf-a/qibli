package com.example.qibli

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray

/**
 * Only the next adhan needs an OS alarm. Keep the rest across process death
 * and reboot. Ordinary prayer bells remain with flutter_local_notifications.
 */
class AdhanReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            TEST -> AdhanService.play(context, "Test Adhan", intent.getStringExtra("sound"))
            ALARM, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> {
                val saved = preferences(context).getString("schedule", null) ?: return
                val alarms = JSONArray(saved)
                val now = System.currentTimeMillis()
                // Never replay an old adhan on boot, update or permission change.
                val due = if (intent.action == ALARM) {
                    alarms.optJSONObject(0)?.takeIf { it.getLong("at") <= now }
                } else null
                scheduleNext(context, alarms, now)
                if (due != null) {
                    AdhanService.play(context, due.getString("title"), due.getString("sound"))
                }
            }
        }
    }

    companion object {
        private const val ALARM = "com.example.qibli.ADHAN"
        private const val TEST = "com.example.qibli.TEST_ADHAN"

        private fun preferences(context: Context) =
            context.getSharedPreferences("adhan_alarms", Context.MODE_PRIVATE)

        private fun operation(context: Context, action: String, sound: String? = null) =
            PendingIntent.getBroadcast(
                context, 0,
                Intent(context, AdhanReceiver::class.java).setAction(action).putExtra("sound", sound),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        fun replace(context: Context, schedule: String) {
            scheduleNext(context, JSONArray(schedule), System.currentTimeMillis())
        }

        fun test(context: Context, delaySeconds: Int, sound: String) {
            schedule(context, System.currentTimeMillis() + delaySeconds * 1000L, operation(context, TEST, sound))
        }

        fun cancelAll(context: Context) {
            replace(context, "[]")
            context.getSystemService(AlarmManager::class.java).cancel(operation(context, TEST))
            context.stopService(Intent(context, AdhanService::class.java))
        }

        private fun scheduleNext(context: Context, alarms: JSONArray, now: Long) {
            while (alarms.length() > 0 && alarms.getJSONObject(0).getLong("at") <= now) {
                alarms.remove(0)
            }
            val operation = operation(context, ALARM)
            if (alarms.length() == 0) {
                preferences(context).edit().remove("schedule").apply()
                context.getSystemService(AlarmManager::class.java).cancel(operation)
                return
            }
            preferences(context).edit().putString("schedule", alarms.toString()).apply()
            schedule(context, alarms.getJSONObject(0).getLong("at"), operation)
        }

        private fun schedule(context: Context, time: Long, operation: PendingIntent) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                try {
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, operation)
                    return
                } catch (_: SecurityException) {
                    // Permission can be revoked between the check and the call.
                }
            }
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, operation)
        }
    }
}
