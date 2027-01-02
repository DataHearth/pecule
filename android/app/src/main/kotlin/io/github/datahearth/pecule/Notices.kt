package io.github.datahearth.pecule

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.getSystemService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

private const val TAG = "Notices"
private const val EXTRA = "notice"

/** The channel of the notification of BackgroundService. The others are named after their kind. */
internal const val SYNC_CHANNEL = "background_sync"

/** Apart from the one of BackgroundService. */
private const val NOTIFICATION = 2

/**
 * Answers lib/app/notices.dart, for the [activity] or, without one, for BankLook, which is told by
 * [onLooked] once the Dart side is done.
 */
class Notices(
    private val context: Context,
    messenger: BinaryMessenger,
    private val activity: Activity? = null,
    private val onLooked: () -> Unit = {},
) : MethodChannel.MethodCallHandler {
    private val channel =
        MethodChannel(messenger, "io.github.datahearth.pecule/notices").also {
            it.setMethodCallHandler(this)
        }
    private val manager = NotificationManagerCompat.from(context)
    private var asking: MethodChannel.Result? = null

    /** What the notification tapped last was about, until the Dart side takes it. */
    private var opened: String? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "allowed" -> result.success(manager.areNotificationsEnabled())
            "ask" -> ask(result)
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            "declare" -> {
                declare(call.arguments())
                result.success(null)
            }
            "syncAllowed" -> result.success(syncAllowed())
            "openSyncSettings" -> {
                openSyncSettings()
                result.success(null)
            }
            "show" -> {
                show(call)
                result.success(null)
            }
            "withdraw" -> {
                withdraw(call.arguments as String)
                result.success(null)
            }
            "takeOpened" -> {
                result.success(opened)
                opened = null
            }
            "lookRegularly" -> {
                BankLook.schedule(context, call.arguments as Boolean)
                result.success(null)
            }
            "looked" -> {
                result.success(null)
                onLooked()
            }
            else -> result.notImplemented()
        }
    }

    private fun ask(result: MethodChannel.Result) {
        val granted =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
        if (granted || activity == null || asking != null) {
            result.success(manager.areNotificationsEnabled())
            return
        }
        asking = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST,
        )
    }

    fun answered() {
        asking?.success(manager.areNotificationsEnabled())
        asking = null
    }

    private fun openSettings() {
        val intent =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            } else {
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", context.packageName, null),
                )
            }
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private fun declare(channels: List<Map<String, String>>?) {
        manager.createNotificationChannelsCompat(
            channels!!.map {
                val id = it.getValue("id")
                val importance =
                    if (id == SYNC_CHANNEL) {
                        NotificationManagerCompat.IMPORTANCE_LOW
                    } else {
                        NotificationManagerCompat.IMPORTANCE_DEFAULT
                    }
                NotificationChannelCompat.Builder(id, importance)
                    .setName(it.getValue("name"))
                    .setDescription(it.getValue("description"))
                    .build()
            },
        )
    }

    /** Null before Android 8, which knows no channels. */
    private fun syncAllowed(): Boolean? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val channel = manager.getNotificationChannelCompat(SYNC_CHANNEL) ?: return true
        return channel.importance != NotificationManagerCompat.IMPORTANCE_NONE
    }

    private fun openSyncSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return openSettings()
        context.startActivity(
            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .putExtra(Settings.EXTRA_CHANNEL_ID, SYNC_CHANNEL)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    private fun show(call: MethodCall) {
        val kind = call.argument<String>("kind")!!
        val text = call.argument<String>("text")
        val notification =
            NotificationCompat.Builder(context, kind)
                .setSmallIcon(R.drawable.ic_launcher_monochrome)
                .setContentTitle(call.argument<String>("title"))
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setContentIntent(open(kind))
                .setAutoCancel(true)
                .build()
        try {
            manager.notify(tag(kind, call.argument<String>("tag")!!), NOTIFICATION, notification)
        } catch (error: SecurityException) {
            // The user took the permission back meanwhile.
            Log.w(TAG, "Not shown", error)
        }
    }

    private fun tag(kind: String, tag: String) = "$kind/$tag"

    private fun open(kind: String) =
        PendingIntent.getActivity(
            context,
            0,
            // The action tells the intents of the kinds apart, which their extra does not.
            Intent(context, MainActivity::class.java)
                .setAction("${context.packageName}.$kind")
                .putExtra(EXTRA, kind)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun withdraw(kind: String) {
        context
            .getSystemService<NotificationManager>()!!
            .activeNotifications
            .filter { it.id == NOTIFICATION && it.tag?.startsWith(tag(kind, "")) == true }
            .forEach { manager.cancel(it.tag, it.id) }
    }

    /** [intent] opened the app, or came to it while it ran. */
    fun opened(intent: Intent) {
        // The recent apps start the app again with the intent it was first opened with.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        opened = intent.getStringExtra(EXTRA) ?: return
        channel.invokeMethod("opened", null)
    }

    /** Has the app that runs read the banks, and calls [done] when it did. */
    fun look(done: () -> Unit) {
        channel.invokeMethod(
            "look",
            null,
            object : MethodChannel.Result {
                override fun success(result: Any?) = done()

                override fun error(code: String, message: String?, details: Any?) = done()

                override fun notImplemented() = done()
            },
        )
    }

    companion object {
        const val REQUEST = 47801
    }
}
