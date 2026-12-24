package com.vortexq8.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Says where in the APK an asset is, so that the app can read parts of
        // it without a copy.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vortexq8.app/assets")
            .setMethodCallHandler { call, result ->
                if (call.method == "locate") {
                    result.success(locate(call.arguments as String))
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun locate(asset: String): Map<String, Any>? =
        try {
            assets.openFd(asset).use {
                mapOf(
                    "path" to applicationInfo.sourceDir,
                    "offset" to it.startOffset,
                    "length" to it.length,
                )
            }
        } catch (_: IOException) {
            null
        }
}
