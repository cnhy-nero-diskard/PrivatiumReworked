package io.github.cnhynerodiskard.privatium

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var lockAlarm: LockAlarm? = null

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
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        lockAlarm?.dispose()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
