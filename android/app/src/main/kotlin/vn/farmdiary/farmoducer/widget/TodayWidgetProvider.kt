package vn.farmdiary.farmoducer.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import vn.farmdiary.farmoducer.R

/** Widget Hôm nay: thời tiết + các ca làm trong ngày (tối đa 6 dòng). */
class TodayWidgetProvider : HomeWidgetProvider() {
    private val rows = intArrayOf(R.id.row_0, R.id.row_1, R.id.row_2, R.id.row_3, R.id.row_4, R.id.row_5)
    private val names = intArrayOf(R.id.name_0, R.id.name_1, R.id.name_2, R.id.name_3, R.id.name_4, R.id.name_5)
    private val subs = intArrayOf(R.id.sub_0, R.id.sub_1, R.id.sub_2, R.id.sub_3, R.id.sub_4, R.id.sub_5)
    private val statuses =
        intArrayOf(R.id.status_0, R.id.status_1, R.id.status_2, R.id.status_3, R.id.status_4, R.id.status_5)

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val d = widgetData
        val count = WidgetKit.int(d, "w.shiftCount").coerceIn(0, rows.size)
        appWidgetIds.forEach { id ->
            val v = RemoteViews(context.packageName, R.layout.widget_today).apply {
                WidgetKit.style(this, d, rows)
                setImageViewResource(
                    R.id.wx_icon,
                    when (WidgetKit.str(d, "w.wxIcon")) {
                        "rain" -> R.drawable.ic_w_rain
                        "sun" -> R.drawable.ic_w_sun
                        "cloud" -> R.drawable.ic_w_cloud
                        else -> R.drawable.ic_w_refresh
                    },
                )
                setTextViewText(R.id.day_title, WidgetKit.str(d, "w.dayTitle", context.getString(R.string.w_today)))
                setTextViewText(R.id.wx_rain, WidgetKit.str(d, "w.wxRain", context.getString(R.string.w_open_app)))
                val now = WidgetKit.str(d, "w.wxNow")
                val temp = WidgetKit.str(d, "w.wxTemp")
                // Không có nhiệt độ hiện tại → hiện khoảng thấp–cao ở dòng lớn.
                setTextViewText(R.id.wx_now, now.ifEmpty { temp })
                setTextViewText(R.id.wx_temp, if (now.isEmpty()) "" else temp)
                setViewVisibility(R.id.wx_temp, if (now.isEmpty() || temp.isEmpty()) View.GONE else View.VISIBLE)
                setTextViewText(R.id.day_sub, WidgetKit.str(d, "w.daySub", context.getString(R.string.w_no_shift)))

                for (i in rows.indices) {
                    if (i >= count) {
                        setViewVisibility(rows[i], View.GONE)
                        continue
                    }
                    setViewVisibility(rows[i], View.VISIBLE)
                    setTextViewText(names[i], WidgetKit.str(d, "w.s$i.name"))
                    val sub = WidgetKit.str(d, "w.s$i.sub")
                    setTextViewText(subs[i], sub)
                    setViewVisibility(subs[i], if (sub.isEmpty()) View.GONE else View.VISIBLE)
                    setTextViewText(statuses[i], WidgetKit.str(d, "w.s$i.status"))
                    WidgetKit.textColor(
                        this,
                        context,
                        statuses[i],
                        when (WidgetKit.str(d, "w.s$i.code")) {
                            "inProgress" -> R.color.w_doing
                            "done" -> R.color.w_primary
                            else -> R.color.w_on_variant
                        },
                    )
                    val sid = Uri.encode(WidgetKit.str(d, "w.s$i.id"))
                    setOnClickPendingIntent(rows[i], WidgetKit.open(context, "shift?id=$sid"))
                }
                val more = WidgetKit.str(d, "w.shiftMore")
                setTextViewText(R.id.shift_more, more)
                setViewVisibility(R.id.shift_more, if (more.isEmpty()) View.GONE else View.VISIBLE)
                setOnClickPendingIntent(R.id.w_root, WidgetKit.open(context, "today"))
            }
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
