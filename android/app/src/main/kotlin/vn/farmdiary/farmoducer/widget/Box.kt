package vn.farmdiary.farmoducer.widget

import android.content.Context
import android.os.Build
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews

/** Khung [w]×[h] dp của một widget: tính cỡ chữ và đặt đệm theo tỉ lệ. */
class Box(context: Context, val w: Int, val h: Int) {
    private val density = context.resources.displayMetrics.density

    /** Cỡ chữ của máy; chặn hai đầu để chữ không tràn khung. */
    private val font = context.resources.configuration.fontScale.coerceIn(0.9f, 1.3f)

    /** Tỉ lệ lớn nhất theo bề ngang; cỡ gốc tính cho widget rộng 300dp. */
    val maxScale = (w / 300f).coerceIn(0.85f, 1.7f)

    /** Các tỉ lệ thử từ lớn xuống [min]. */
    fun scales(min: Float): Sequence<Float> =
        generateSequence(maxScale) { it - 0.04f }.takeWhile { it >= minOf(min, maxScale) - 0.001f }

    fun text(size: Float, s: Float) = size * s * font

    /** Chiều cao một dòng chữ (dp), gồm khoảng đệm sẵn của phông. */
    fun line(size: Float, s: Float) = text(size, s) * 1.34f

    fun setText(v: RemoteViews, id: Int, size: Float, s: Float) =
        v.setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, text(size, s))

    /** Cỡ chữ lớn nhất ≤ [size]·[s] mà [chars] ký tự vẫn nằm trong [width] dp. */
    fun setTextFit(v: RemoteViews, id: Int, size: Float, s: Float, chars: Int, width: Float) {
        val fit = width / (chars.coerceAtLeast(1) * 0.6f)
        v.setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, minOf(text(size, s), fit))
    }

    fun pad(v: RemoteViews, id: Int, x: Float, top: Float, bottom: Float = top) =
        v.setViewPadding(id, px(x), px(top), px(x), px(bottom))

    /** Đổi cỡ hình (Android 12+; máy cũ giữ cỡ trong layout). */
    fun icon(v: RemoteViews, id: Int, size: Float) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            v.setViewLayoutWidth(id, size, TypedValue.COMPLEX_UNIT_DIP)
            v.setViewLayoutHeight(id, size, TypedValue.COMPLEX_UNIT_DIP)
        }
    }

    fun show(v: RemoteViews, id: Int, on: Boolean) =
        v.setViewVisibility(id, if (on) View.VISIBLE else View.GONE)

    private fun px(dp: Float) = (dp * density).toInt()
}
