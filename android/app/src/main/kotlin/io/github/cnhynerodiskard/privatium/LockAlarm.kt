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
 * Wakes the app when it is time to lock the journal.
 *
 * Android freezes an app a minute or so after it leaves the screen, and its timers with it,
 * so the Dart side can't do this alone. The alarm is inexact, because exact ones need a
 * permission of their own: it can be late by up to three quarters of the time asked for.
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
            "set" -> alarms.setAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + (call.arguments as Number).toLong(),
                intent,
            )
            "cancel" -> alarms.cancel(intent)
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    fun dispose() {
        alarms.cancel(intent)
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
