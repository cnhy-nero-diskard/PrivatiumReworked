package io.github.cnhynerodiskard.privatium

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Makes sure that the journal is locked in time while the app is off screen.
 *
 * [LockService] keeps the app running, so that the Dart side can watch the time. The alarm is
 * for when the whole phone sleeps, or when that service couldn't start. It is inexact, because
 * exact ones need a permission of their own: it can be late by up to three quarters of the
 * time asked for.
 *
 * The Dart side is LockAlarm in lib/vault/lock_alarm.dart.
 */
class LockAlarm(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "privatium/lock_alarm")
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val intent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, Receiver::class.java),
        PendingIntent.FLAG_IMMUTABLE,
    )

    init {
        channel.setMethodCallHandler(this)
        current = this
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "set" -> set((call.arguments as Number).toLong())
            "cancel" -> cancel()
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private fun set(delay: Long) {
        LockService.start(context)
        alarms.setAndAllowWhileIdle(
            AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + delay,
            intent,
        )
    }

    private fun cancel() {
        LockService.stop(context)
        alarms.cancel(intent)
    }

    fun dispose() {
        cancel()
        if (current === this) current = null
    }

    class Receiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            // Without a running app there is no key in memory, and nothing to lock.
            val channel = current?.channel ?: return
            // Keeps the app awake until the journal is closed.
            val pending = goAsync()
            channel.invokeMethod(
                "due",
                null,
                object : MethodChannel.Result {
                    override fun success(result: Any?) = pending.finish()

                    override fun error(code: String, message: String?, details: Any?) =
                        pending.finish()

                    override fun notImplemented() = pending.finish()
                },
            )
        }
    }

    private companion object {
        var current: LockAlarm? = null
    }
}
