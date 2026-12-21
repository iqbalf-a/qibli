package com.example.qibli

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

class CompactPrayerWidget : PrayerWidget()
class ExtraWidePrayerWidget : PrayerWidget()

// Keep the original provider as the single receiver for system events and alarms.
open class PrayerWidget : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            REFRESH, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> refresh(context)
            else -> super.onReceive(context, intent)
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        refresh(context)
    }

    override fun onDisabled(context: Context) {
        if (!isInstalled(context)) {
            context.getSystemService(AlarmManager::class.java).cancel(refreshIntent(context))
        }
    }

    companion object {
        private const val REFRESH = "com.example.qibli.REFRESH_WIDGET"
        private val cells = intArrayOf(
            R.id.widget_fajr, R.id.widget_dhuhr, R.id.widget_asr,
            R.id.widget_maghrib, R.id.widget_isha,
        )

        private val providers = mapOf(
            3 to CompactPrayerWidget::class.java,
            4 to PrayerWidget::class.java,
            5 to ExtraWidePrayerWidget::class.java,
        )

        private fun widgetIds(context: Context): IntArray {
            val manager = AppWidgetManager.getInstance(context)
            return providers.values.fold(intArrayOf()) { ids, provider ->
                ids + manager.getAppWidgetIds(ComponentName(context, provider))
            }
        }

        fun isInstalled(context: Context) = widgetIds(context).isNotEmpty()

        private fun preferences(context: Context) =
            context.getSharedPreferences("prayer_widget", Context.MODE_PRIVATE)

        fun save(context: Context, schedule: String?) {
            preferences(context).edit().putString("schedule", schedule).apply()
            refresh(context)
        }

        fun requestPin(context: Context, columns: Int): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
            val manager = AppWidgetManager.getInstance(context)
            if (!manager.isRequestPinAppWidgetSupported) return false
            val provider = providers[columns] ?: return false
            val preview = Bundle().apply {
                putParcelable(AppWidgetManager.EXTRA_APPWIDGET_PREVIEW, render(context).first)
            }
            return manager.requestPinAppWidget(ComponentName(context, provider), preview, null)
        }

        private fun refreshIntent(context: Context) = PendingIntent.getBroadcast(
            context, 0, Intent(context, PrayerWidget::class.java).setAction(REFRESH),
            PendingIntent.FLAG_IMMUTABLE,
        )

        private fun refresh(context: Context) {
            val ids = widgetIds(context)
            if (ids.isEmpty()) return
            val (views, nextChange) = render(context)
            AppWidgetManager.getInstance(context).updateAppWidget(ids, views)
            // Only one non-wakeup alarm for all copies. No notification permission needed.
            val alarms = context.getSystemService(AlarmManager::class.java)
            val intent = refreshIntent(context)
            if (nextChange == null) {
                alarms.cancel(intent)
            } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                alarms.setExact(AlarmManager.RTC, nextChange, intent)
            } else {
                alarms.set(AlarmManager.RTC, nextChange, intent)
            }
        }

        private fun render(context: Context): Pair<RemoteViews, Long?> {
            val views = RemoteViews(context.packageName, R.layout.prayer_widget)
            val open = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE),
            )
            val now = Instant.now()
            val zone = ZoneId.systemDefault()
            val today = now.atZone(zone).toLocalDate()
            val tomorrow = today.plusDays(1)
            views.setTextViewText(R.id.widget_date, today.format(DateTimeFormatter.ofPattern("EEE, d MMM")))
            val schedule = preferences(context).getString("schedule", null)?.let { JSONObject(it) }
            val days = schedule?.optJSONObject("days")
            val times = days?.optJSONArray(today.toString())
            if (times == null) {
                // Launchers can reapply the layout. Explicitly clear the old city and times.
                val message = if (schedule == null) R.string.prayer_widget_empty else R.string.prayer_widget_refresh
                views.setTextViewText(R.id.widget_city, "Qibli")
                views.setTextViewText(R.id.widget_next, context.getString(message))
                for (id in cells) views.setTextViewText(id, "--:--")
                return views to null
            }
            views.setTextViewText(R.id.widget_city, schedule.getString("city"))
            val clock = DateTimeFormatter.ofPattern("HH:mm", Locale.ROOT).withZone(zone)
            val prayers = context.resources.getStringArray(R.array.widget_prayers)
            var nextChange = tomorrow.atStartOfDay(zone).toInstant().toEpochMilli()
            var nextLabel: String? = null
            for ((index, id) in cells.withIndex()) {
                val instant = times.optLong(index, 0L)
                if (instant == 0L) {
                    views.setTextViewText(id, "--:--")
                    continue
                }
                val time = clock.format(Instant.ofEpochMilli(instant))
                views.setTextViewText(id, time)
                if (instant > now.toEpochMilli() && nextLabel == null) {
                    nextLabel = context.getString(R.string.prayer_widget_next, prayers[index], time)
                    nextChange = minOf(nextChange, instant)
                    views.setTextColor(id, context.getColor(R.color.widget_accent))
                } else {
                    views.setTextColor(id, context.getColor(R.color.widget_text))
                }
            }
            if (nextLabel == null) {
                val fajr = days.optJSONArray(tomorrow.toString())?.optLong(0, 0L) ?: 0L
                nextLabel = if (fajr > 0) {
                    context.getString(
                        R.string.prayer_widget_tomorrow, prayers.first(),
                        clock.format(Instant.ofEpochMilli(fajr)),
                    )
                } else context.getString(R.string.prayer_widget_refresh)
            }
            views.setTextViewText(R.id.widget_next, nextLabel)
            return views to nextChange
        }
    }
}
