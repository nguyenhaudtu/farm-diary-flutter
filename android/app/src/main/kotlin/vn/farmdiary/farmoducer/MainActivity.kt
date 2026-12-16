package vn.farmdiary.farmoducer

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

open class MainActivity : FlutterActivity() {
    private val logoAliases = mapOf(
        "notebook" to ".MainActivity",
        "durian" to ".LogoDurian",
        "seedling" to ".LogoSeedling",
        "field" to ".LogoField",
        "tree" to ".LogoTree",
        "wheat" to ".LogoWheat",
    )

    // Bật alias của logo chọn, tắt các alias khác (không tắt ứng dụng đang chạy).
    private fun setLauncherIcon(code: String) {
        val chosen = if (logoAliases.containsKey(code)) code else "notebook"
        for ((key, name) in logoAliases) {
            packageManager.setComponentEnabledSetting(
                ComponentName(this, "${packageName}$name"),
                if (key == chosen) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Dart gọi khi bàn phím đã tắt mà chiều cao bàn phím vẫn bị giữ lại
        // (khoảng đen ở đáy màn hình): bắt Android tính lại phần đệm hệ thống.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "farm_diary/window")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "refreshInsets" -> {
                        window.decorView.requestApplyInsets()
                        result.success(null)
                    }
                    "setLauncherIcon" -> {
                        setLauncherIcon(call.arguments as? String ?: "notebook")
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
