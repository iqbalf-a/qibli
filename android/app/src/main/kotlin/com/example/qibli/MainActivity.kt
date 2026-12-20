package com.example.qibli

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.IOException

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "qibli/adhan_alarms").setMethodCallHandler { call, result ->
            when (call.method) {
                "replace" -> AdhanReceiver.replace(this, call.arguments as String)
                "test" -> AdhanReceiver.test(
                    this, call.argument<Int>("delaySeconds")!!, call.argument<String>("sound")!!,
                )
                "cancelAll" -> AdhanReceiver.cancelAll(this)
                else -> return@setMethodCallHandler result.notImplemented()
            }
            result.success(null)
        }
        MethodChannel(messenger, "qibli/prayer_widget").setMethodCallHandler { call, result ->
            when (call.method) {
                "hasWidgets" -> result.success(PrayerWidget.isInstalled(this))
                "update" -> {
                    PrayerWidget.save(this, call.arguments as? String)
                    result.success(null)
                }
                "pin" -> result.success(PrayerWidget.requestPin(this))
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            messenger,
            "qibli/adhan",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            if (call.method != "readSound") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val resource = adhanResource(call.arguments as? String)
            if (resource == null) {
                result.error("unknown_sound", "Unknown adhan sound", null)
                return@setMethodCallHandler
            }
            try {
                result.success(resources.openRawResource(resource).use { it.readBytes() })
            } catch (error: IOException) {
                result.error("read_failed", error.message, null)
            }
        }
    }
}
