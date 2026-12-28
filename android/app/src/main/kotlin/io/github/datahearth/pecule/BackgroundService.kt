package io.github.datahearth.pecule

import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

private const val TAG = "BackgroundService"
private const val CHANNEL = "background_sync"
private const val NOTIFICATION = 1

/**
 * Keeps the process running, and on the network, while the app is in the background. It does
 * nothing more: the Dart side, which lives as long as the activity, answers the other devices.
 */
class BackgroundService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val started =
            try {
                ServiceCompat.startForeground(
                    this,
                    NOTIFICATION,
                    notification(intent!!),
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE,
                )
                true
            } catch (error: RuntimeException) {
                Log.w(TAG, "Not kept running", error)
                stopSelf()
                false
            }
        waiting?.success(started)
        waiting = null
        return START_NOT_STICKY
    }

    private fun notification(intent: Intent) =
        NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle(intent.getStringExtra("title"))
            .setContentIntent(
                PendingIntent.getActivity(
                    this,
                    0,
                    packageManager.getLaunchIntentForPackage(packageName),
                    PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()

    /** Answers lib/app/background.dart, which waits for each answer before it asks again. */
    class Handler(private val context: Context) : MethodChannel.MethodCallHandler {
        override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
            when (call.method) {
                "start" -> start(call, result)
                "stop" -> {
                    stop(context)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        private fun start(call: MethodCall, result: MethodChannel.Result) {
            NotificationManagerCompat.from(context).createNotificationChannel(
                NotificationChannelCompat.Builder(
                    CHANNEL,
                    NotificationManagerCompat.IMPORTANCE_LOW,
                ).setName(call.argument<String>("channel")!!).build(),
            )
            val intent =
                Intent(context, BackgroundService::class.java)
                    .putExtra("title", call.argument<String>("title"))
            waiting = result
            try {
                // Not startForegroundService: stopped before it shows its notification, as when
                // the activity is destroyed right away, the system would crash the app.
                context.startService(intent)
            } catch (error: IllegalStateException) {
                Log.w(TAG, "Not kept running", error)
                waiting = null
                result.success(false)
            }
        }
    }

    companion object {
        private var waiting: MethodChannel.Result? = null

        fun stop(context: Context) {
            context.stopService(Intent(context, BackgroundService::class.java))
        }
    }
}
