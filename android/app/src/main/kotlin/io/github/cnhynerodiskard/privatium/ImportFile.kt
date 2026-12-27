package io.github.cnhynerodiskard.privatium

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.system.Os
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.EOFException
import java.util.concurrent.Executors

/**
 * Lets someone choose a file to import, and reads it for the Dart side.
 *
 * It is read where it is, a part at a time. A copy of it in the app's own folder would be a
 * journal that isn't encrypted. No permission is needed, as Android only lets the app read
 * the file that was chosen.
 *
 * The Dart side is ImportFile in lib/imports/import_file.dart.
 */
class ImportFile(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())

    // Everything about the file happens here, one after the other. It can take a while, such
    // as when the file is in the cloud and has to be downloaded first.
    private val reader = Executors.newSingleThreadExecutor()
    private var file: ParcelFileDescriptor? = null

    /** Waits for someone to choose. */
    private var choosing: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) =
        MethodChannel(messenger, "privatium/import_file").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "choose" -> choose(result)
            "cancel" -> {
                activity.finishActivity(REQUEST)
                result.success(null)
            }
            "read" -> {
                val start = call.argument<Number>("start")!!.toLong()
                val count = call.argument<Number>("count")!!.toInt()
                answer(result) { read(start, count) }
            }
            "close" -> answer(result) { close() }
            else -> result.notImplemented()
        }
    }

    private fun choose(result: MethodChannel.Result) {
        // Nobody waits for the last one any more.
        choosing?.success(null)
        choosing = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
        try {
            activity.startActivityForResult(intent, REQUEST)
        } catch (_: ActivityNotFoundException) {
            choosing = null
            result.error("unreadable", null, null)
        }
    }

    fun onActivityResult(request: Int, data: Intent?) {
        if (request != REQUEST) return
        val result = choosing ?: return
        choosing = null
        val chosen = data?.data ?: return result.success(null)
        answer(result) { open(chosen) }
    }

    /** Returns how long the file is. */
    private fun open(chosen: Uri): Long {
        close()
        val opened = activity.contentResolver.openFileDescriptor(chosen, "r")!!
        // Unknown for a stream, which can only be read from start to end.
        if (opened.statSize < 0) {
            opened.close()
            throw NotHereException()
        }
        file = opened
        return opened.statSize
    }

    private fun read(start: Long, count: Int): ByteArray {
        val bytes = ByteArray(count)
        var done = 0
        while (done < count) {
            val some = Os.pread(file!!.fileDescriptor, bytes, done, count - done, start + done)
            if (some == 0) throw EOFException()
            done += some
        }
        return bytes
    }

    private fun close() {
        file?.close()
        file = null
    }

    private fun answer(result: MethodChannel.Result, work: () -> Any?) = reader.execute {
        val answer = runCatching(work)
        main.post {
            answer.onSuccess { result.success(if (it == Unit) null else it) }.onFailure {
                // Without its message, which can have the name of the file in it.
                val problem = if (it is NotHereException) "elsewhere" else "unreadable"
                result.error(problem, null, null)
            }
        }
    }

    fun dispose() {
        reader.execute { close() }
        reader.shutdown()
    }

    private class NotHereException : Exception()

    private companion object {
        const val REQUEST = 0x1f1e
    }
}
