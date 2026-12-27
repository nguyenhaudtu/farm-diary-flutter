package vn.farmdiary.farmoducer.widget

import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import vn.farmdiary.farmoducer.R

/** Widget Hôm nay: thời tiết, tiết khí và các ca làm trong ngày. */
class TodayWidgetProvider : FitWidgetProvider() {
    override val fallback = 300 to 220

    private companion object {
        const val MAX_ROWS = 8
        const val EDGE = 12f

        // Cỡ chữ gốc ở tỉ lệ 1.
        const val TITLE = 17f
        const val NOW = 22f
        const val NOTE = 14f
        const val NAME = 16f
    }

    /** Một cách bày: tỉ lệ chữ, số dòng chữ mỗi ca (1–3), có dòng âm lịch, số ca hiện. */
    private data class Plan(
        val s: Float,
        val lines: Int,
        val next: Boolean,
        val rows: Int,
        val info: Boolean = true,
        val extra: Float = 0f,
    )

    private fun headH(b: Box, s: Float) =
        maxOf(b.line(TITLE, s) + b.line(NOTE, s), b.line(NOW, s) + b.line(NOTE, s))

    private fun topH(b: Box, s: Float, next: Boolean) =
        2 * EDGE + headH(b, s) + 6 * s + b.line(NOTE, s) * (if (next) 2 else 1)

    /** Khoảng cách phía trên mỗi khung ca. */
    private fun gap(s: Float, lines: Int) = (if (lines == 1) 4 else 6) * s

    private fun rowH(b: Box, s: Float, lines: Int) =
        gap(s, lines) + 12 * s + b.line(NAME, s) + b.line(NOTE, s) * (lines - 1)

    /** [mats]: ca nào có phân thuốc, vật tư (thêm một dòng ở mức chi tiết 3). */
    private fun plan(b: Box, mats: List<Boolean>, total: Int): Plan {
        val count = mats.size
        fun rowsH(s: Float, lines: Int) = mats.fold(0f) { sum, mat ->
            sum + rowH(b, s, if (mat) lines else minOf(lines, 2))
        }
        // Ưu tiên: đủ mọi ca → nhiều chi tiết → chữ to.
        val tiers = listOf(
            Triple(3, true, 1.2f),
            Triple(2, true, 1.2f),
            Triple(3, true, 1f),
            Triple(2, true, 1f),
            Triple(2, false, 1f),
            Triple(1, false, 1f),
        ).filter { mats.any { m -> m } || it.first < 3 }
        val moreH = if (total > count) b.line(NOTE, 1f) + 4 else 0f
        for ((lines, next, min) in tiers) {
            if (min > b.maxScale && min > 1f) continue
            for (s in b.scales(min)) {
                val left = b.h - topH(b, s, next) - moreH - rowsH(s, lines)
                if (left < 0) continue
                // Chỗ dư chia cho khung ca cao thêm, tối đa 10dp mỗi phía.
                val extra = if (count == 0) 0f else (left / count / 2).coerceAtMost(10 * s)
                return Plan(s, lines, next, count, extra = extra)
            }
        }
        // Không đủ chỗ cho mọi ca: hiện bớt, còn lại gom vào "+n ca khác".
        val s = minOf(1f, b.maxScale)
        val more = b.line(NOTE, s) + 4
        val fit = ((b.h - topH(b, s, false) - more) / rowH(b, s, 1)).toInt()
        if (fit >= 1) return Plan(s, 1, false, minOf(fit, count))
        val info = b.h >= topH(b, s, false)
        return Plan(s, 1, false, 0, info)
    }

    override fun render(context: Context, data: SharedPreferences, box: Box): RemoteViews {
        val count = WidgetKit.int(data, "w.shiftCount").coerceIn(0, MAX_ROWS)
        val total = maxOf(count, WidgetKit.int(data, "w.shiftTotal"))
        val mats = (0 until count).map { WidgetKit.str(data, "w.s$it.mat").isNotEmpty() }
        val p = plan(box, mats, total)
        val s = p.s

        return RemoteViews(context.packageName, R.layout.widget_today).apply {
            WidgetKit.style(this, data, intArrayOf())
            head(this, context, data, box, p)

            removeAllViews(R.id.shift_list)
            for (i in 0 until p.rows) addView(R.id.shift_list, row(context, data, box, p, i))

            val hidden = total - p.rows
            // Không hiện được ca nào thì dòng "n ca · còn k" đã đủ.
            box.show(this, R.id.shift_more, hidden > 0 && p.rows > 0)
            setTextViewText(
                R.id.shift_more,
                WidgetKit.str(data, "w.moreTpl", "+{0}").replace("{0}", "$hidden"),
            )
            box.setText(this, R.id.shift_more, NOTE, minOf(s, 1f))
            setOnClickPendingIntent(R.id.w_root, WidgetKit.open(context, "today"))
        }
    }

    private fun head(v: RemoteViews, context: Context, d: SharedPreferences, b: Box, p: Plan) {
        val s = p.s
        v.setImageViewResource(
            R.id.wx_icon,
            when (WidgetKit.str(d, "w.wxIcon")) {
                "rain" -> R.drawable.ic_w_rain
                "sun" -> R.drawable.ic_w_sun
                "cloud" -> R.drawable.ic_w_cloud
                else -> R.drawable.ic_w_refresh
            },
        )
        b.icon(v, R.id.wx_icon, 38 * s)
        v.setTextViewText(R.id.day_title, WidgetKit.str(d, "w.dayTitle", context.getString(R.string.w_today)))
        val term = WidgetKit.str(d, "w.term")
        val rain = WidgetKit.str(d, "w.wxRain", context.getString(R.string.w_open_app))
        // Widget quá thấp: tiết khí dời lên dòng thời tiết.
        v.setTextViewText(R.id.wx_rain, if (p.info || term.isEmpty()) rain else "$term · $rain")
        val now = WidgetKit.str(d, "w.wxNow")
        val temp = WidgetKit.str(d, "w.wxTemp")
        // Không có nhiệt độ hiện tại → hiện khoảng thấp–cao ở dòng lớn.
        v.setTextViewText(R.id.wx_now, now.ifEmpty { temp })
        v.setTextViewText(R.id.wx_temp, if (now.isEmpty()) "" else temp)
        b.show(v, R.id.wx_temp, now.isNotEmpty() && temp.isNotEmpty())
        b.setText(v, R.id.day_title, TITLE, s)
        b.setText(v, R.id.wx_rain, NOTE, s)
        b.setText(v, R.id.wx_now, if (now.isEmpty()) TITLE else NOW, s)
        b.setText(v, R.id.wx_temp, NOTE, s)

        b.show(v, R.id.w_info, p.info)
        v.setTextViewText(R.id.day_sub, WidgetKit.str(d, "w.daySub", context.getString(R.string.w_no_shift)))
        v.setTextViewText(R.id.term, term)
        b.setText(v, R.id.day_sub, NOTE, s)
        b.setText(v, R.id.term, NOTE, s)
        b.pad(v, R.id.w_info, 4f, 6 * s, 0f)

        val next = WidgetKit.str(d, "w.termNext")
        b.show(v, R.id.term_next, p.next && next.isNotEmpty())
        v.setTextViewText(R.id.term_next, next)
        b.setText(v, R.id.term_next, NOTE, s)
    }

    private fun row(context: Context, d: SharedPreferences, b: Box, p: Plan, i: Int): RemoteViews =
        RemoteViews(context.packageName, R.layout.widget_today_row).apply {
            WidgetKit.tile(this, d, R.id.row)
            b.pad(this, R.id.row_gap, 0f, gap(p.s, p.lines), 0f)
            b.pad(this, R.id.row, 12 * p.s, 6 * p.s + p.extra)
            setTextViewText(R.id.row_name, WidgetKit.str(d, "w.s$i.name"))
            b.setText(this, R.id.row_name, NAME, p.s)

            fun note(id: Int, key: String, on: Boolean) {
                val t = WidgetKit.str(d, key)
                setTextViewText(id, t)
                b.show(this, id, on && t.isNotEmpty())
                b.setText(this, id, NOTE, p.s)
            }
            note(R.id.row_sub, "w.s$i.sub", p.lines >= 2)
            note(R.id.row_mat, "w.s$i.mat", p.lines >= 3)

            setTextViewText(R.id.row_status, WidgetKit.str(d, "w.s$i.status"))
            b.setText(this, R.id.row_status, NOTE, p.s)
            WidgetKit.textColor(
                this,
                context,
                R.id.row_status,
                when (WidgetKit.str(d, "w.s$i.code")) {
                    "inProgress" -> R.color.w_doing
                    "done" -> R.color.w_primary
                    else -> R.color.w_on_variant
                },
            )
            val sid = Uri.encode(WidgetKit.str(d, "w.s$i.id"))
            setOnClickPendingIntent(R.id.row, WidgetKit.open(context, "shift?id=$sid"))
        }
}
