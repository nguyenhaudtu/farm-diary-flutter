package vn.farmdiary.farmoducer.widget

import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import vn.farmdiary.farmoducer.R

/** Widget Thống kê tháng này: Chi phí, Tiền công, Còn nợ, Ca đã làm. */
class StatsWidgetProvider : FitWidgetProvider() {
    override val fallback = 300 to 170

    private companion object {
        const val EDGE = 12f
        const val GAP = 8f

        // Cỡ chữ gốc ở tỉ lệ 1.
        const val TITLE = 16f
        const val LABEL = 14f
        const val VALUE = 24f
        const val NOTE = 13f
    }

    /** Một ô số: khóa dữ liệu và các ô chữ. */
    private class Tile(val key: String, val labelKey: String, val label: Int, val value: Int, val sub: Int, val name: Int)

    private val tiles = listOf(
        Tile("w.cost", "w.lCost", R.id.lbl_cost, R.id.val_cost, R.id.sub_cost, R.string.w_cost),
        Tile("w.labor", "w.lLabor", R.id.lbl_labor, R.id.val_labor, R.id.sub_labor, R.string.w_labor),
        Tile("w.owed", "w.lOwed", R.id.lbl_owed, R.id.val_owed, R.id.sub_owed, R.string.w_owed),
        Tile("w.done", "w.lDone", R.id.lbl_done, R.id.val_done, R.id.sub_done, R.string.w_done),
    )

    /** Một cách bày: tỉ lệ chữ và các phần được hiện. */
    private data class Plan(
        val s: Float,
        val parts: Boolean = false,
        val sub: Boolean = false,
        val head: Boolean = true,
        val rows: Int = 2,
    )

    private fun need(b: Box, p: Plan, parts: Int): Float {
        val s = p.s
        val tile = b.line(LABEL, s) + b.line(VALUE, s) + (if (p.sub) b.line(NOTE, s) else 0f) + 8 * s
        val head = if (p.head) b.line(TITLE, s) + GAP else 0f
        val list = if (p.parts) parts * partH(b, s) else 0f
        return 2 * EDGE + head + p.rows * tile + (p.rows - 1) * GAP + list
    }

    private fun partH(b: Box, s: Float) = 6 * s + b.line(LABEL, s) + 8

    private fun plan(b: Box, parts: Int): Plan {
        // Ưu tiên: đủ 4 ô → nhiều chi tiết → chữ to.
        val tiers = listOf(
            Plan(1.1f, parts = true, sub = true),
            Plan(1f, sub = true),
            Plan(0.9f),
            Plan(0.85f, head = false),
            Plan(0.85f, head = false, rows = 1),
        )
        for (t in tiers) {
            if (t.parts && parts == 0) continue
            for (s in b.scales(t.s)) {
                val p = t.copy(s = s)
                if (need(b, p, parts) <= b.h) return p
            }
        }
        return Plan(0.8f, head = false, rows = 1)
    }

    override fun render(context: Context, data: SharedPreferences, box: Box): RemoteViews {
        val parts = WidgetKit.int(data, "w.partCount").coerceIn(0, 4)
        val p = plan(box, parts)
        val s = p.s
        val inner = (box.w - 2 * EDGE - GAP) / 2 - 2 * 12

        return RemoteViews(context.packageName, R.layout.widget_stats).apply {
            WidgetKit.style(this, data, intArrayOf(R.id.tile_0, R.id.tile_1, R.id.tile_2, R.id.tile_3))
            box.show(this, R.id.w_head, p.head)
            box.pad(this, R.id.tiles_1, 0f, if (p.head) GAP else 0f, 0f)
            setTextViewText(
                R.id.stat_title,
                WidgetKit.str(data, "w.statTitle", context.getString(R.string.w_this_month)),
            )
            setTextViewText(R.id.stat_updated, WidgetKit.str(data, "w.updated"))
            box.setText(this, R.id.stat_title, TITLE, s)
            box.setText(this, R.id.stat_updated, NOTE, s)
            box.icon(this, R.id.stat_icon, 20 * s)

            box.show(this, R.id.tiles_2, p.rows > 1)
            // Cỡ số chung cho 4 ô, theo số dài nhất.
            val longest = tiles.maxOf { WidgetKit.str(data, it.key, "–").length }
            for (t in tiles) {
                setTextViewText(t.label, WidgetKit.str(data, t.labelKey, context.getString(t.name)))
                setTextViewText(t.value, WidgetKit.str(data, t.key, "–"))
                val sub = WidgetKit.str(data, "${t.key}Sub")
                setTextViewText(t.sub, sub)
                box.show(this, t.sub, p.sub && sub.isNotEmpty())
                box.setText(this, t.label, LABEL, s)
                box.setTextFit(this, t.value, VALUE, s, longest, inner)
                // Chữ thường hẹp hơn chữ đậm: nới khung tính thêm 1/5.
                box.setTextFit(this, t.sub, NOTE, s, sub.length, inner * 1.2f)
            }
            WidgetKit.textColor(
                this,
                context,
                R.id.val_owed,
                if (WidgetKit.bool(data, "w.owedPos")) R.color.w_money_out else R.color.w_on_surface,
            )

            removeAllViews(R.id.parts)
            if (p.parts) {
                for (i in 0 until parts) {
                    addView(
                        R.id.parts,
                        RemoteViews(context.packageName, R.layout.widget_stats_row).apply {
                            val pct = WidgetKit.int(data, "w.p$i.pct")
                            setTextViewText(R.id.part_name, "${WidgetKit.str(data, "w.p$i.name")} · $pct%")
                            setTextViewText(R.id.part_val, WidgetKit.str(data, "w.p$i.val"))
                            setProgressBar(R.id.part_bar, 100, pct, false)
                            box.setText(this, R.id.part_name, LABEL, s)
                            box.setText(this, R.id.part_val, LABEL, s)
                            box.pad(this, R.id.part, 4f, 6 * s, 0f)
                        },
                    )
                }
            }
            setOnClickPendingIntent(R.id.w_root, WidgetKit.open(context, "stats"))
        }
    }
}
