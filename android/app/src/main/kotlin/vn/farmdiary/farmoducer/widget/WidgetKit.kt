package vn.farmdiary.farmoducer.widget

import android.app.PendingIntent
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import vn.farmdiary.farmoducer.AppActivity
import vn.farmdiary.farmoducer.R

/** Tiện ích chung cho 3 widget: mở app theo đường dẫn, đọc khóa `w.*` an toàn. */
internal object WidgetKit {
    /** Mở app với `farmdiary://widget/<path>` (Dart xử lý trong HomeWidgetHost). */
    fun open(context: Context, path: String): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(
            context,
            AppActivity::class.java,
            Uri.parse("farmdiary://widget/$path"),
        )

    /**
     * Kính / Phẳng theo Cài đặt › Giao diện của app (`w.glass`, `w.glassAlpha`).
     * Android không cho widget làm mờ hình nền nên Kính chỉ là nền trong suốt + viền sáng.
     */
    fun style(v: RemoteViews, data: SharedPreferences, tiles: IntArray, buttons: Boolean = false) {
        val glass = bool(data, "w.glass")
        val alpha = if (glass) int(data, "w.glassAlpha").coerceIn(90, 255) else 255
        v.setInt(android.R.id.background, "setImageAlpha", alpha)
        v.setViewVisibility(R.id.w_edge, if (glass) View.VISIBLE else View.GONE)
        val back = when {
            buttons -> if (glass) R.drawable.widget_glass_btn else R.drawable.widget_btn_bg
            else -> if (glass) R.drawable.widget_glass_tile else R.drawable.widget_tile_bg
        }
        tiles.forEach { v.setInt(it, "setBackgroundResource", back) }
    }

    /** Nền ô (dòng ca) theo Kính / Phẳng. */
    fun tile(v: RemoteViews, data: SharedPreferences, id: Int) = v.setInt(
        id,
        "setBackgroundResource",
        if (bool(data, "w.glass")) R.drawable.widget_glass_tile else R.drawable.widget_tile_bg,
    )

    /**
     * Màu chữ theo tài nguyên. Android 12+ để màn hình chính tự lấy màu, nên đổi
     * Sáng / Tối là chữ đổi theo ngay, không chờ app cập nhật widget.
     */
    fun textColor(v: RemoteViews, context: Context, viewId: Int, color: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            v.setColor(viewId, "setTextColor", color)
        } else {
            v.setTextColor(viewId, context.getColor(color))
        }
    }

    fun str(data: SharedPreferences, key: String, fallback: String = ""): String =
        try {
            data.getString(key, null)?.takeIf { it.isNotEmpty() } ?: fallback
        } catch (_: ClassCastException) {
            fallback
        }

    fun bool(data: SharedPreferences, key: String): Boolean =
        try {
            data.getBoolean(key, false)
        } catch (_: ClassCastException) {
            false
        }

    fun int(data: SharedPreferences, key: String): Int =
        try {
            data.getInt(key, 0)
        } catch (_: ClassCastException) {
            try {
                data.getLong(key, 0L).toInt()
            } catch (_: ClassCastException) {
                0
            }
        }
}
