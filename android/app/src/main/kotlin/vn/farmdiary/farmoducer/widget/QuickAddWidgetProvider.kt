package vn.farmdiary.farmoducer.widget

import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import vn.farmdiary.farmoducer.R

/** Widget Thêm nhanh: mở thẳng form Thêm ca / Phân thuốc / Vật tư. */
class QuickAddWidgetProvider : FitWidgetProvider() {
    override val fallback = 300 to 70

    private class Button(val id: Int, val icon: Int, val label: Int, val key: String, val name: Int, val path: String)

    private val buttons = listOf(
        Button(R.id.btn_shift, R.id.ico_shift, R.id.lbl_shift, "w.aShift", R.string.w_add_shift, "add/shift"),
        Button(R.id.btn_drug, R.id.ico_drug, R.id.lbl_drug, "w.aDrug", R.string.w_add_drug, "add/drug"),
        Button(R.id.btn_supply, R.id.ico_supply, R.id.lbl_supply, "w.aSupply", R.string.w_add_supply, "add/supply"),
    )

    override fun render(context: Context, data: SharedPreferences, box: Box): RemoteViews {
        // Biểu tượng 26 + chữ 14 + đệm vừa trong 80dp ở tỉ lệ 1; rộng và cao cùng quyết định.
        val s = minOf(box.w / 300f, box.h / 80f).coerceIn(0.8f, 1.9f)
        val inner = (box.w - 2 * 8 - 4 * 4) / 3f - 2 * 4
        return RemoteViews(context.packageName, R.layout.widget_quick_add).apply {
            WidgetKit.style(this, data, buttons.map { it.id }.toIntArray(), buttons = true)
            val names = buttons.map { WidgetKit.str(data, it.key, context.getString(it.name)) }
            val longest = names.maxOf { it.length }
            buttons.forEachIndexed { i, b ->
                setTextViewText(b.label, names[i])
                box.setTextFit(this, b.label, 14f, s, longest, inner)
                box.icon(this, b.icon, 26 * s)
                setOnClickPendingIntent(b.id, WidgetKit.open(context, b.path))
            }
        }
    }
}
