package vn.farmdiary.farmoducer.widget

import android.app.PendingIntent
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import vn.farmdiary.farmoducer.MainActivity

/** Tiện ích chung cho 3 widget: mở app theo đường dẫn, đọc khóa `w.*` an toàn. */
internal object WidgetKit {
    /** Mở app với `farmdiary://widget/<path>` (Dart xử lý trong HomeWidgetHost). */
    fun open(context: Context, path: String): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("farmdiary://widget/$path"),
        )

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
