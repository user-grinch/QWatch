package com.grinch.qwatch

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var linkChannel: MethodChannel? = null

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        WatchLinkService.disconnectRequestListener = null
        linkChannel?.setMethodCallHandler(null)
        linkChannel = null
        super.onDestroy()
    }

    /** `com.grinch.qwatch/link`: Dart starts/stops [WatchLinkService] as the watch connects/disconnects. */
    private fun configureLinkChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.grinch.qwatch/link")
        linkChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> result.success(WatchLinkService.start(applicationContext, call.argument<String>("name")))
                "stop" -> {
                    WatchLinkService.stop(applicationContext)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        WatchLinkService.disconnectRequestListener = {
            val target = linkChannel
            if (target == null) {
                false
            } else {
                mainHandler.post { target.invokeMethod("disconnectRequested", null) }
                true
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureLinkChannel(flutterEngine)
    }
}
