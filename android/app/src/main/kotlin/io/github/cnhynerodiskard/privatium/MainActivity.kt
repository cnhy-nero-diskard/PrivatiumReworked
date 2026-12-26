package io.github.cnhynerodiskard.privatium

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var lockAlarm: LockAlarm? = null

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
