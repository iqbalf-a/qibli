package com.example.qibli

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.text.SpannableString
import android.text.style.StyleSpan
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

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

    // The arc is drawn for the widget's size, so redraw it after a resize.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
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
        private val labels = intArrayOf(
            R.id.widget_label_fajr, R.id.widget_label_dhuhr, R.id.widget_label_asr,
            R.id.widget_label_maghrib, R.id.widget_label_isha,
        )

        // Schedule positions, written by buildWidgetSchedule in Dart.
        private const val FAJR = 0
        private const val DHUHR = 1
        private const val ASR = 2
        private const val MAGHRIB = 3
        private const val ISHA = 4
        private const val SUNRISE = 5

        // The sky turns red and orange this long before Maghrib.
        private const val SUNSET_LEAD_MS = 45 * 60 * 1000L
        // Schedules saved before sunrise was added: assume sunrise this long after Fajr.
        private const val SUNRISE_FALLBACK_MS = 80 * 60 * 1000L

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
            val (width, height) = defaultSize(columns)
            val preview = Bundle().apply {
                putParcelable(
                    AppWidgetManager.EXTRA_APPWIDGET_PREVIEW,
                    render(context, width, height).first,
                )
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
            val manager = AppWidgetManager.getInstance(context)
            var nextChange: Long? = null
            // Each copy can have its own size, and the arc is drawn to fit it.
            for (id in ids) {
                val (width, height) = widgetSize(context, manager, id)
                val (views, change) = render(context, width, height)
                manager.updateAppWidget(id, views)
                nextChange = change
            }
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

        /** Width and height in dp, as the launcher reports them for the current orientation. */
        private fun widgetSize(context: Context, manager: AppWidgetManager, id: Int): Pair<Int, Int> {
            val options = manager.getAppWidgetOptions(id)
            val landscape = context.resources.configuration.orientation ==
                Configuration.ORIENTATION_LANDSCAPE
            val width = options.getInt(
                if (landscape) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH
                else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,
            )
            // Launchers do not all report the height they use. The smaller of
            // the two is safe: the arc is drawn no taller than its space.
            val height = min(
                options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT),
                options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT),
            )
            if (width <= 0 || height <= 0) return defaultSize(4)
            return width to height
        }

        private fun defaultSize(columns: Int) = (columns * 73) to 120

        private fun render(context: Context, widthDp: Int, heightDp: Int): Pair<RemoteViews, Long?> {
            val views = RemoteViews(context.packageName, R.layout.prayer_widget)
            val open = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE),
            )
            val now = Instant.now()
            val nowMs = now.toEpochMilli()
            val zone = ZoneId.systemDefault()
            val today = now.atZone(zone).toLocalDate()
            val tomorrow = today.plusDays(1)
            val midnight = tomorrow.atStartOfDay(zone).toInstant().toEpochMilli()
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
                paint(context, views, Phase.UNKNOWN, widthDp, heightDp, ArcState(null, BooleanArray(5)))
                return views to null
            }
            val instants = LongArray(6) { times.optLong(it, 0L) }
            views.setTextViewText(R.id.widget_city, schedule.getString("city"))
            val clock = DateTimeFormatter.ofPattern("HH:mm", Locale.ROOT).withZone(zone)
            val prayers = context.resources.getStringArray(R.array.widget_prayers)
            val (phase, phaseChange) = phaseAt(instants, nowMs)
            var next = (0 until 5).firstOrNull { instants[it] > nowMs }
            var nextLabel: String? = null
            for ((index, id) in cells.withIndex()) {
                val instant = instants[index]
                if (instant == 0L) {
                    views.setTextViewText(id, "--:--")
                    continue
                }
                val time = clock.format(Instant.ofEpochMilli(instant))
                if (index == next) {
                    nextLabel = context.getString(R.string.prayer_widget_next, prayers[index], time)
                    views.setTextViewText(id, bold(time))
                } else {
                    views.setTextViewText(id, time)
                }
            }
            val passed = BooleanArray(5) { instants[it] != 0L && instants[it] <= nowMs }
            if (next == null) {
                // After Isha the arc points at tomorrow's Fajr, like the label.
                val fajr = days.optJSONArray(tomorrow.toString())?.optLong(FAJR, 0L) ?: 0L
                nextLabel = if (fajr > 0) {
                    next = FAJR
                    context.getString(
                        R.string.prayer_widget_tomorrow, prayers.first(),
                        clock.format(Instant.ofEpochMilli(fajr)),
                    )
                } else context.getString(R.string.prayer_widget_refresh)
            }
            views.setTextViewText(R.id.widget_next, nextLabel)
            paint(context, views, phase, widthDp, heightDp, ArcState(next, passed))
            val upcoming = instants.take(5).filter { it > nowMs }
            val nextChange = (upcoming + listOfNotNull(phaseChange)).minOrNull()?.coerceAtMost(midnight) ?: midnight
            return views to nextChange
        }

        private fun bold(text: String) = SpannableString(text).apply {
            setSpan(StyleSpan(Typeface.BOLD), 0, length, 0)
        }

        /**
         * The sky phase at [now] and when it next changes, from today's
         * Fajr, Dhuhr, Asr, Maghrib, Isha and sunrise (0 when missing).
         */
        internal fun phaseAt(t: LongArray, now: Long): Pair<Phase, Long?> {
            val sunrise = when {
                t[SUNRISE] != 0L -> t[SUNRISE]
                t[FAJR] != 0L -> t[FAJR] + SUNRISE_FALLBACK_MS
                else -> 0L
            }
            // Short winter afternoons: red-orange never starts before Asr.
            val sunset = if (t[MAGHRIB] == 0L) 0L else max(t[MAGHRIB] - SUNSET_LEAD_MS, t[ASR])
            val starts = listOf(
                t[FAJR] to Phase.DAWN,
                sunrise to Phase.MORNING,
                t[DHUHR] to Phase.NOON,
                t[ASR] to Phase.AFTERNOON,
                sunset to Phase.SUNSET,
                t[MAGHRIB] to Phase.DUSK,
                t[ISHA] to Phase.NIGHT,
            ).filter { it.first != 0L }.sortedBy { it.first }
            val phase = starts.lastOrNull { it.first <= now }?.second ?: Phase.NIGHT
            return phase to starts.firstOrNull { it.first > now }?.first
        }

        private fun paint(
            context: Context,
            views: RemoteViews,
            phase: Phase,
            widthDp: Int,
            heightDp: Int,
            arc: ArcState,
        ) {
            views.setInt(R.id.widget_root, "setBackgroundResource", phase.background)
            views.setTextColor(R.id.widget_city, phase.text)
            views.setTextColor(R.id.widget_date, phase.muted)
            views.setTextColor(R.id.widget_next, phase.accent)
            for (id in labels) views.setTextColor(id, phase.muted)
            for ((index, id) in cells.withIndex()) {
                views.setTextColor(id, if (index == arc.next) phase.accent else phase.text)
            }
            views.setImageViewBitmap(R.id.widget_arc, drawArc(context, phase, widthDp, heightDp, arc))
        }

        /** Which dot is next and which prayers have passed. */
        private class ArcState(val next: Int?, val passed: BooleanArray)

        /**
         * Draws the app icon's sun path: an arc with one dot per prayer,
         * centred over that prayer's column. Passed prayers are filled, the
         * next one is large and glowing, and the rest are rings.
         */
        private fun drawArc(context: Context, phase: Phase, widthDp: Int, heightDp: Int, arc: ArcState): Bitmap {
            // Root padding is 8dp per side and 6dp top and bottom; the times row
            // has a 3dp margin. The header and two rows hold about 47dp of text
            // at the default font size, and grow with the user's font scale.
            val w = max(widthDp - 16, 120).toFloat()
            val text = 47f * context.resources.configuration.fontScale
            val h = (heightDp - 15 - text).coerceIn(44f, 90f)
            val scale = min(context.resources.displayMetrics.density, 3f)
            val bitmap = Bitmap.createBitmap((w * scale).toInt(), (h * scale).toInt(), Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            canvas.scale(scale, scale)

            val columns = FloatArray(5) { w * (it + 0.5f) / 5 }
            val centre = w / 2
            val half = (columns[4] - columns[0]) / 2
            // The arc's ends sit a little above its centre line, as in the icon.
            val rx = half / cos(Math.toRadians(14.0)).toFloat()
            val base = h - ArcGeometry.BASE_FROM_BOTTOM
            // Leave room above the top of the arc for the next prayer's glow.
            val ry = max(base - ArcGeometry.GLOW_REACH - 1f, 12f)
            fun y(x: Float) = base - ry * sin(acos(((centre - x) / rx).toDouble())).toFloat()
            fun path(fromX: Float, toX: Float) = Path().apply {
                val steps = 48
                for (k in 0..steps) {
                    val x = fromX + (toX - fromX) * k / steps
                    if (k == 0) moveTo(x, y(x)) else lineTo(x, y(x))
                }
            }

            val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 3.5f
                strokeCap = Paint.Cap.ROUND
                color = phase.arc
            }
            line.alpha = 90
            canvas.drawPath(path(columns[0], columns[4]), line)
            val lastPassed = arc.passed.indexOfLast { it }
            if (lastPassed > 0) {
                line.alpha = 217
                canvas.drawPath(path(columns[0], columns[lastPassed]), line)
            }

            val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = phase.arc }
            canvas.drawRoundRect(
                RectF(columns[0] - 8, base + 6, columns[4] + 8, base + 8.5f),
                1.25f,
                1.25f,
                Paint(fill).apply { alpha = 90 },
            )
            val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 1.6f
                color = phase.arc
                alpha = 204
            }
            val glow = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = phase.accent
                alpha = 90
                maskFilter = BlurMaskFilter(ArcGeometry.GLOW_BLUR, BlurMaskFilter.Blur.NORMAL)
            }
            val accent = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = phase.accent }
            for ((index, x) in columns.withIndex()) {
                val dotY = y(x)
                when {
                    index == arc.next -> {
                        canvas.drawCircle(x, dotY, ArcGeometry.GLOW_RADIUS, glow)
                        canvas.drawCircle(x, dotY, 8.5f, accent)
                    }
                    arc.passed[index] -> canvas.drawCircle(x, dotY, 5f, fill)
                    else -> canvas.drawCircle(x, dotY, 4.5f, ring)
                }
            }
            return bitmap
        }
    }

    /** Must match @dimen/widget_next_bottom, which places the label above the horizon. */
    private object ArcGeometry {
        const val BASE_FROM_BOTTOM = 14f

        /** The next prayer's glow, and how far it reaches from the dot's centre. */
        const val GLOW_RADIUS = 15f
        const val GLOW_BLUR = 4f
        const val GLOW_REACH = GLOW_RADIUS + GLOW_BLUR
    }

    /** Widget colours through the day, from night blue to sunset red-orange. */
    enum class Phase(
        val background: Int,
        val accent: Int,
        val text: Int,
        val muted: Int,
        val arc: Int,
    ) {
        // No schedule yet: the app icon's teal.
        UNKNOWN(R.drawable.prayer_widget_background, 0xFF9DEBDA.toInt(), 0xFFF5FAFA.toInt(), 0xFFB4CBCD.toInt(), 0xFF5FB8B0.toInt()),
        NIGHT(R.drawable.prayer_widget_bg_night, 0xFFB9B4FF.toInt(), 0xFFEEF0FF.toInt(), 0xFF9EA3C9.toInt(), 0xFF8F8AD9.toInt()),
        DAWN(R.drawable.prayer_widget_bg_dawn, 0xFFFFB7C8.toInt(), 0xFFF7EEF6.toInt(), 0xFFC7B6CC.toInt(), 0xFFD79AB0.toInt()),
        MORNING(R.drawable.prayer_widget_bg_morning, 0xFFFFE6A1.toInt(), 0xFFF4FBFF.toInt(), 0xFFBFE0EC.toInt(), 0xFFA9DCEB.toInt()),
        NOON(R.drawable.prayer_widget_bg_noon, 0xFFFFF2BF.toInt(), 0xFFF4FEFF.toInt(), 0xFFC2EAF0.toInt(), 0xFFB6EEF3.toInt()),
        AFTERNOON(R.drawable.prayer_widget_bg_afternoon, 0xFFFFE9B0.toInt(), 0xFFFFF8EA.toInt(), 0xFFEBD3A6.toInt(), 0xFFF2CF8A.toInt()),
        SUNSET(R.drawable.prayer_widget_bg_sunset, 0xFFFFE3A8.toInt(), 0xFFFFF5EC.toInt(), 0xFFFFCFA8.toInt(), 0xFFFFC58A.toInt()),
        DUSK(R.drawable.prayer_widget_bg_dusk, 0xFFFFB3C1.toInt(), 0xFFFCEFF4.toInt(), 0xFFD9B2C6.toInt(), 0xFFE59AB4.toInt()),
    }
}
