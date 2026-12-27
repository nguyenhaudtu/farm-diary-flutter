package vn.farmdiary.farmoducer.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Widget co giãn: mỗi cỡ (dp) màn hình chính báo về được vẽ riêng một bản,
 * kéo to / nhỏ là vẽ lại ngay với cỡ chữ, khung và mức chi tiết vừa chỗ.
 */
abstract class FitWidgetProvider : HomeWidgetProvider() {
    /** Cỡ mặc định (dp) khi màn hình chính chưa báo cỡ. */
    protected abstract val fallback: Pair<Int, Int>

    protected abstract fun render(context: Context, data: SharedPreferences, box: Box): RemoteViews

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) = appWidgetIds.forEach { draw(context, appWidgetManager, it, widgetData) }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        draw(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context))
    }

    private fun draw(context: Context, manager: AppWidgetManager, id: Int, data: SharedPreferences) {
        val o = manager.getAppWidgetOptions(id)
        fun at(w: Int, h: Int) = render(context, data, Box(context, w, h))

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            @Suppress("DEPRECATION")
            val sizes = o.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
                ?.filter { it.width > 0 && it.height > 0 }?.distinct()?.take(8)
            if (!sizes.isNullOrEmpty()) {
                val views = sizes.associateWith { at(it.width.toInt(), it.height.toInt()) }
                manager.updateAppWidget(id, views.values.singleOrNull() ?: RemoteViews(views))
                return
            }
        }
        val minW = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        val maxW = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH)
        val minH = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
        val maxH = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        if (minW <= 0 || minH <= 0) {
            manager.updateAppWidget(id, at(fallback.first, fallback.second))
            return
        }
        // Dọc: hẹp ngang, cao dọc. Ngang: ngược lại.
        val portrait = at(minW, maxOf(minH, maxH))
        val landscape = at(maxOf(minW, maxW), minH)
        manager.updateAppWidget(id, RemoteViews(landscape, portrait))
    }
}
