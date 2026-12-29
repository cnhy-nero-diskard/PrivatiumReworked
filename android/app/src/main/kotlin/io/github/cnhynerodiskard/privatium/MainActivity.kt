package io.github.cnhynerodiskard.privatium

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var lockAlarm: LockAlarm? = null
    private val importFile = ImportFile(this)
    private val googleAccount = GoogleAccount(this)
    private val appUpdate = AppUpdate(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        // Blocks screenshots and screen recording of every screen, and blanks the
        // app in the recent apps list.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        BiometricSeal(this).register(messenger)
        lockAlarm = LockAlarm(applicationContext, messenger)
        importFile.register(messenger)
        googleAccount.register(messenger)
        appUpdate.register(messenger)
        // The Dart side is lib/sync/this_device.dart.
        MethodChannel(messenger, "privatium/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "name" -> {
                    // What someone has called it, or else what it was sold as.
                    val name =
                        Settings.Global.getString(contentResolver, Settings.Global.DEVICE_NAME)
                    result.success(name ?: Build.MODEL)
                }
                "version" -> {
                    val app = packageManager.getPackageInfo(packageName, 0)
                    result.success(
                        mapOf("version" to app.versionName, "build" to app.longVersionCode))
                }
                else -> result.notImplemented()
            }
        }
        // The Dart side is keepScreenOn in lib/widgets/screen.dart.
        MethodChannel(messenger, "privatium/screen").setMethodCallHandler { call, result ->
            if (call.arguments == true) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
            result.success(null)
        }
    }

    override fun onResume() {
        super.onResume()
        appUpdate.onResume()
    }

    override fun onPause() {
        appUpdate.onPause()
        super.onPause()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        importFile.onActivityResult(requestCode, data)
        googleAccount.onActivityResult(requestCode, data)
        appUpdate.onActivityResult(requestCode)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        lockAlarm?.dispose()
        importFile.dispose()
        appUpdate.dispose()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
