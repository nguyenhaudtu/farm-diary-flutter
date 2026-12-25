package vn.farmdiary.farmoducer.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import vn.farmdiary.farmoducer.R

/** Widget Thêm nhanh: mở thẳng form Thêm ca / Phân thuốc / Vật tư. */
class QuickAddWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val d = widgetData
        appWidgetIds.forEach { id ->
            val v = RemoteViews(context.packageName, R.layout.widget_quick_add).apply {
                WidgetKit.style(this, d, intArrayOf(R.id.btn_shift, R.id.btn_drug, R.id.btn_supply), buttons = true)
                setTextViewText(R.id.lbl_shift, WidgetKit.str(d, "w.aShift", context.getString(R.string.w_add_shift)))
                setTextViewText(R.id.lbl_drug, WidgetKit.str(d, "w.aDrug", context.getString(R.string.w_add_drug)))
                setTextViewText(R.id.lbl_supply, WidgetKit.str(d, "w.aSupply", context.getString(R.string.w_add_supply)))
                setOnClickPendingIntent(R.id.btn_shift, WidgetKit.open(context, "add/shift"))
                setOnClickPendingIntent(R.id.btn_drug, WidgetKit.open(context, "add/drug"))
                setOnClickPendingIntent(R.id.btn_supply, WidgetKit.open(context, "add/supply"))
            }
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
