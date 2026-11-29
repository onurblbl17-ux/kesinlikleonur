package com.kesinlikleonur.vardiyam

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

class ShiftWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val cal = Calendar.getInstance()
        val today = fmt.format(cal.time)
        cal.add(Calendar.DAY_OF_MONTH, 1)
        val tomorrow = fmt.format(cal.time)
        val days = try {
            JSONObject(widgetData.getString("days", null) ?: "{}")
        } catch (e: Exception) {
            JSONObject()
        }
        val t = days.optJSONObject(today)
        val n = days.optJSONObject(tomorrow)

        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.shift_widget)
            val bg = safeColor(t?.optString("c"), "#2d3a8f")
            val fg = safeColor(t?.optString("tc"), "#ffffff")
            views.setInt(R.id.w_root, "setBackgroundColor", bg)
            views.setTextColor(R.id.w_label, fg)
            views.setTextColor(R.id.w_name, fg)
            views.setTextColor(R.id.w_time, fg)
            views.setTextColor(R.id.w_next, fg)
            views.setTextViewText(R.id.w_name, t?.optString("n") ?: "Vardiyam")
            views.setTextViewText(R.id.w_time, t?.optString("h") ?: "Uygulamayı bir kez aç")
            views.setTextViewText(
                R.id.w_next,
                if (n != null) "Yarın: " + n.optString("n") + "  " + n.optString("h") else ""
            )
            val pi = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
            views.setOnClickPendingIntent(R.id.w_root, pi)
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    private fun safeColor(value: String?, fallback: String): Int {
        return try {
            Color.parseColor(if (value.isNullOrEmpty()) fallback else value)
        } catch (e: Exception) {
            Color.parseColor(fallback)
        }
    }
}
