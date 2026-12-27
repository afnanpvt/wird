package com.afnan.wird

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * The home screen widgets. Everything they show is prepared by the app
 * (lib/services/home_widgets.dart) for the next two weeks and left in
 * filesDir/widget, so they turn over at midnight without starting Flutter.
 */
abstract class WirdWidget : AppWidgetProvider() {
    protected abstract fun views(context: Context, state: JSONObject, now: Calendar): RemoteViews

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (ids.isEmpty()) return
        val views = views(context, readState(context), Calendar.getInstance())
        manager.updateAppWidget(ids, views)
    }

    protected fun dir(context: Context) = File(context.filesDir, "widget")

    private fun readState(context: Context): JSONObject =
        try {
            JSONObject(File(dir(context), "state.json").readText())
        } catch (e: Exception) {
            JSONObject()
        }

    /** The place the light suits at this hour. */
    protected fun scenery(now: Calendar): Int = when (now.get(Calendar.HOUR_OF_DAY)) {
        in 5..8 -> R.drawable.widget_hills
        in 9..12 -> R.drawable.widget_sea
        in 13..16 -> R.drawable.widget_desert
        in 17..19 -> R.drawable.widget_lake
        else -> R.drawable.widget_snow
    }

    protected fun open(context: Context, link: String?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (link != null) intent.data = Uri.parse(link)
        return PendingIntent.getActivity(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    companion object {
        fun key(day: Calendar): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(day.time)

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for (widget in listOf(VerseWidget(), StreakWidget())) {
                val ids = manager.getAppWidgetIds(ComponentName(context, widget.javaClass))
                widget.onUpdate(context, manager, ids)
            }
        }
    }
}

class VerseWidget : WirdWidget() {
    override fun views(context: Context, state: JSONObject, now: Calendar): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_verse)
        views.setImageViewResource(R.id.scenery, scenery(now))
        val today = key(now)
        val verse = state.optJSONObject("verses")?.optJSONObject(today)
        val arabic = verse?.let { BitmapFactory.decodeFile(File(dir(context), "$today.png").path) }
        if (verse == null || arabic == null) {
            // Nothing prepared for today: the app has not been opened lately.
            views.setViewVisibility(R.id.arabic, View.GONE)
            views.setTextViewText(R.id.translation, context.getString(R.string.widget_verse_empty))
            views.setTextViewText(R.id.reference, "")
            views.setOnClickPendingIntent(R.id.root, open(context, null))
            return views
        }
        views.setViewVisibility(R.id.arabic, View.VISIBLE)
        views.setImageViewBitmap(R.id.arabic, arabic)
        views.setContentDescription(R.id.arabic, verse.getString("arabic"))
        views.setTextViewText(R.id.translation, verse.getString("text"))
        views.setTextViewText(R.id.reference, verse.getString("ref"))
        views.setOnClickPendingIntent(
            R.id.root, open(context, "wird://read/${verse.getInt("surah")}/${verse.getInt("ayah")}")
        )
        return views
    }
}

class StreakWidget : WirdWidget() {
    private val dots = intArrayOf(R.id.d0, R.id.d1, R.id.d2, R.id.d3, R.id.d4, R.id.d5, R.id.d6)
    private val letters = intArrayOf(R.id.l0, R.id.l1, R.id.l2, R.id.l3, R.id.l4, R.id.l5, R.id.l6)

    override fun views(context: Context, state: JSONObject, now: Calendar): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_streak)
        views.setImageViewResource(R.id.scenery, scenery(now))
        val today = key(now)
        // ISO dates compare correctly as text.
        val streak = if (state.optString("streakStandsUntil") >= today) state.optInt("streak") else 0
        val read = state.optJSONArray("read").let { days ->
            (0 until (days?.length() ?: 0)).map { days!!.getString(it) }.toSet()
        }
        views.setTextViewText(R.id.streak, "$streak")
        views.setTextViewText(R.id.today, context.getString(if (today in read) R.string.widget_read_today else R.string.widget_not_yet))
        for (i in 0..6) {
            val day = (now.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, i - 6) }
            views.setTextViewText(letters[i], "SMTWTFS".substring(day.get(Calendar.DAY_OF_WEEK) - 1).take(1))
            views.setImageViewResource(dots[i], if (key(day) in read) R.drawable.widget_dot_on else R.drawable.widget_dot_off)
        }
        views.setOnClickPendingIntent(R.id.root, open(context, null))
        return views
    }
}
