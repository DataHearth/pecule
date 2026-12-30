package io.github.datahearth.pecule

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import androidx.core.content.getSystemService
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

private const val JOB = 1
private const val VERSION = "version"

/** The Dart side decides which banks are due: this is only how often it is asked. */
private const val PERIOD = 60 * 60 * 1000L

/**
 * Reads the banks while the app is away: through the app when it still runs, else by starting
 * lookInBackground (lib/main.dart) without any screen.
 */
class BankLook : JobService() {
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        // Until an update is opened once, the databases may still be those of the version before:
        // only the app itself may upgrade them.
        if (params.extras.getLong(VERSION) != version(this)) return false
        val app = MainActivity.notices
        if (app != null) {
            app.look { jobFinished(params, false) }
        } else {
            // The system gives up on a job that is slow to answer, as starting an engine may be.
            main.post { start { jobFinished(params, false) } }
        }
        return true
    }

    // What runs comes to its end by itself: cut in the middle of a write, it could leave a
    // database locked for the app.
    override fun onStopJob(params: JobParameters) = false

    private fun start(done: () -> Unit) {
        if (engine != null) return done()
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val engine = FlutterEngine(applicationContext).also { this.engine = it }
        Notices(applicationContext, engine.dartExecutor.binaryMessenger) {
            // Not from within a call of the engine itself.
            main.post {
                engine.destroy()
                this.engine = null
                done()
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "lookInBackground"),
        )
    }

    companion object {
        private fun version(context: Context) =
            PackageInfoCompat.getLongVersionCode(
                context.packageManager.getPackageInfo(context.packageName, 0),
            )

        fun schedule(context: Context, on: Boolean) {
            val scheduler = context.getSystemService<JobScheduler>()!!
            if (!on) return scheduler.cancel(JOB)
            val version = version(context)
            // Scheduled again, it would stop if it runs, and wait for a whole period.
            val pending = scheduler.allPendingJobs.firstOrNull { it.id == JOB }
            if (pending?.extras?.getLong(VERSION) == version) return
            scheduler.schedule(
                JobInfo.Builder(JOB, ComponentName(context, BankLook::class.java))
                    .setPeriodic(PERIOD)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .setExtras(PersistableBundle().apply { putLong(VERSION, version) })
                    .build(),
            )
        }
    }
}
