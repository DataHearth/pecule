package io.github.datahearth.pecule

import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var own: Notices? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "pecule/device").setMethodCallHandler { call, result ->
            if (call.method == "name") {
                result.success(deviceName())
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "io.github.datahearth.pecule/app_switcher")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setHidden" -> {
                        hideInRecents(call.arguments as Boolean)
                        result.success(null)
                    }
                    "blocksScreenshots" ->
                        result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(messenger, "io.github.datahearth.pecule/updates")
            .setMethodCallHandler(AppUpdates(this))
        MethodChannel(messenger, "io.github.datahearth.pecule/background")
            .setMethodCallHandler(BackgroundService.Handler(applicationContext))
        own = Notices(applicationContext, messenger, this).also { it.opened(intent) }
        notices = own
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        // Android may create the next activity before it destroys this one.
        if (notices === own) notices = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        own?.opened(intent)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == Notices.REQUEST) own?.answered()
    }

    // The Flutter engine goes with the activity: nothing is left to answer the other devices.
    override fun onDestroy() {
        BackgroundService.stop(this)
        super.onDestroy()
    }

    /** The name its user gave the device, or its model. */
    private fun deviceName(): String =
        Settings.Global.getString(contentResolver, "device_name")
            ?.takeIf { it.isNotBlank() }
            ?: Build.MODEL

    private fun hideInRecents(hidden: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!hidden)
        } else if (hidden) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    companion object {
        /** Those of the app while it runs, for BankLook. */
        var notices: Notices? = null
            private set
    }
}
