package vn.farmdiary.farmoducer.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import vn.farmdiary.farmoducer.R

/** Widget Thống kê tháng này: Chi phí, Tiền công, Còn nợ, Ca đã làm. */
class StatsWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val d = widgetData
        appWidgetIds.forEach { id ->
            val v = RemoteViews(context.packageName, R.layout.widget_stats).apply {
                WidgetKit.style(this, d, intArrayOf(R.id.tile_0, R.id.tile_1, R.id.tile_2, R.id.tile_3))
                setTextViewText(
                    R.id.stat_title,
                    WidgetKit.str(d, "w.statTitle", context.getString(R.string.w_this_month)),
                )
                setTextViewText(R.id.stat_updated, WidgetKit.str(d, "w.updated"))
                setTextViewText(R.id.lbl_cost, WidgetKit.str(d, "w.lCost", context.getString(R.string.w_cost)))
                setTextViewText(R.id.lbl_labor, WidgetKit.str(d, "w.lLabor", context.getString(R.string.w_labor)))
                setTextViewText(R.id.lbl_owed, WidgetKit.str(d, "w.lOwed", context.getString(R.string.w_owed)))
                setTextViewText(R.id.lbl_done, WidgetKit.str(d, "w.lDone", context.getString(R.string.w_done)))
                setTextViewText(R.id.val_cost, WidgetKit.str(d, "w.cost", "–"))
                setTextViewText(R.id.val_labor, WidgetKit.str(d, "w.labor", "–"))
                setTextViewText(R.id.val_owed, WidgetKit.str(d, "w.owed", "–"))
                setTextViewText(R.id.val_done, WidgetKit.str(d, "w.done", "–"))
                WidgetKit.textColor(
                    this,
                    context,
                    R.id.val_owed,
                    if (WidgetKit.bool(d, "w.owedPos")) R.color.w_money_out else R.color.w_on_surface,
                )
                setOnClickPendingIntent(R.id.w_root, WidgetKit.open(context, "stats"))
            }
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
