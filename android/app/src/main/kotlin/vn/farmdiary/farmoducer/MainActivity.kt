package vn.farmdiary.farmoducer

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
                    else -> result.notImplemented()
                }
            }
    }
}
