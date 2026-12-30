package io.github.cnhynerodiskard.privatium

import android.app.Activity
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageInstaller.SessionParams
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Hands a new version of the app to Android, which asks before it installs it.
 *
 * That takes two steps. Checking the file and writing it into a session can happen while the
 * journal is open. Once that session is committed, Android can end the app at any time, so by
 * then everything has to be saved and closed.
 *
 * The Dart side is AndroidInstaller in lib/updates/app_installer.dart.
 */
class AppUpdate(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val packages get() = activity.packageManager
    private val installer get() = packages.packageInstaller
    private var channel: MethodChannel? = null

    /** Waits for someone to come back from the setting. */
    private var asking: MethodChannel.Result? = null

    /** The session that Android has now. */
    private var committed: Int? = null

    /** What Android wants to ask, until it is on screen. */
    private var question: Intent? = null
    private var isInFront = false

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "privatium/app_update").also {
            it.setMethodCallHandler(this)
        }
        current = this
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "systemLevel" -> result.success(Build.VERSION.SDK_INT)
            "isAllowed" -> result.success(packages.canRequestPackageInstalls())
            "askToAllow" -> askToAllow(result)
            "prepare" -> {
                val apk = File(call.argument<String>("apk")!!)
                val build = call.argument<Number>("build")!!.toLong()
                answer(result) {
                    check(apk, build)
                    write(apk)
                }
            }
            "commit" -> {
                val session = call.arguments as Int
                committed = session
                answer(result) { commit(session) }
            }
            "giveUp" -> {
                committed = null
                question = null
                answer(result) { giveUp() }
            }
            else -> result.notImplemented()
        }
    }

    private fun askToAllow(result: MethodChannel.Result) {
        asking?.success(false)
        asking = result
        val setting = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.fromParts("package", activity.packageName, null),
        )
        try {
            activity.startActivityForResult(setting, REQUEST)
        } catch (_: ActivityNotFoundException) {
            onActivityResult(REQUEST)
        }
    }

    fun onActivityResult(request: Int) {
        if (request != REQUEST) return
        asking?.success(packages.canRequestPackageInstalls())
        asking = null
    }

    /**
     * Android would refuse an older version and another key too, but without saying much. And it
     * would install another app next to this one.
     */
    private fun check(apk: File, build: Long) {
        if (!apk.exists()) throw FileNotFoundException()
        // Some versions only read the certificates of a file for the older of the two.
        @Suppress("DEPRECATION")
        val certificates =
            PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_SIGNATURES
        val update =
            packages.getPackageArchiveInfo(apk.path, certificates) ?: throw Refused("unreadable")
        if (update.packageName != activity.packageName) throw Refused("otherApp")
        val installed = packages.getPackageInfo(
            activity.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        if (update.longVersionCode != build || build <= installed.longVersionCode) {
            throw Refused("otherBuild")
        }
        // An app can change its key if the old one vouches for the new one. Then both are here.
        val keys = update.signingInfo?.signingCertificateHistory.orEmpty().toSet()
        val key = installed.signingInfo?.apkContentsSigners.orEmpty().toSet()
        if (key.isEmpty() || !keys.containsAll(key)) throw Refused("otherKey")
    }

    /** Returns the id of the session. */
    private fun write(apk: File): Int {
        val params = SessionParams(SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(activity.packageName)
        params.setSize(apk.length())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(SessionParams.USER_ACTION_REQUIRED)
        }
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { session ->
                session.openWrite("base.apk", 0, apk.length()).use { written ->
                    apk.inputStream().use { it.copyTo(written) }
                    session.fsync(written)
                }
            }
        } catch (failure: Exception) {
            installer.abandonSession(id)
            throw failure
        }
        return id
    }

    private fun commit(session: Int) {
        // Android adds how it went, so this can't be immutable. It is for one receiver only,
        // which no other app can reach.
        val mutable =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val answer = PendingIntent.getBroadcast(
            activity,
            session,
            Intent(activity, Receiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        )
        installer.openSession(session).use { it.commit(answer.intentSender) }
    }

    /** Each one takes as much space as the app, and Android may still ask about it. */
    private fun giveUp() {
        for (session in installer.mySessions) {
            try {
                installer.abandonSession(session.sessionId)
            } catch (_: SecurityException) {
                // It has just ended.
            }
        }
    }

    private fun onAnswer(answer: Intent) {
        val session = answer.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
        val status =
            answer.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            if (session != committed) return
            @Suppress("DEPRECATION")
            question = answer.getParcelableExtra(Intent.EXTRA_INTENT)
            ask()
            return
        }
        // After an install, there is a new app in the place of this one.
        channel?.invokeMethod(
            "notInstalled",
            mapOf(
                "session" to session,
                "status" to status,
                "message" to answer.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE),
                "isUnverified" to answer.hasExtra(UNVERIFIED),
            ),
        )
    }

    /** Android only lets an app that is in front show something. */
    private fun ask() {
        val intent = question ?: return
        if (!isInFront) return
        question = null
        activity.startActivity(intent)
    }

    fun onResume() {
        isInFront = true
        ask()
    }

    fun onPause() {
        isInFront = false
    }

    private fun answer(result: MethodChannel.Result, work: () -> Any?) = worker.execute {
        val answer = runCatching(work)
        main.post {
            answer.onSuccess { result.success(if (it == Unit) null else it) }.onFailure {
                val problem = when (it) {
                    is Refused -> it.problem
                    is FileNotFoundException -> "gone"
                    is IOException -> "noSpace"
                    else -> "failed"
                }
                result.error(problem, it.message, null)
            }
        }
    }

    fun dispose() {
        worker.shutdown()
        if (current === this) current = null
    }

    class Receiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            // Without a running app, nobody waits for it.
            current?.onAnswer(intent)
        }
    }

    private class Refused(val problem: String) : Exception()

    private companion object {
        const val REQUEST = 0xa99
        var current: AppUpdate? = null

        /**
         * Android adds this if it couldn't make sure who has made the app. The constant for it
         * is newer than the version that this is compiled for.
         */
        const val UNVERIFIED = "android.content.pm.extra.DEVELOPER_VERIFICATION_FAILURE_REASON"
    }
}
