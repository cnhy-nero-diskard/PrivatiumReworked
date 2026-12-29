import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key for release builds. tool/android_key.sh makes it, and Git ignores this file.
val key = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.reader().use { load(it) }
}
gradle.taskGraph.whenReady {
    if (key.isEmpty && hasTask(":app:validateSigningRelease")) {
        throw GradleException(
            "There is no key to sign a release build with. See Release builds in the README.")
    }
}

android {
    namespace = "io.github.cnhynerodiskard.privatium"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.cnhynerodiskard.privatium"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 9 is the first version where the Keystore can tie a key to a fingerprint
        // or face prompt that the system itself shows.
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appName"] = "Privatium"
    }

    signingConfigs {
        create("release") {
            storeFile = key.getProperty("storeFile")?.let { file(it) }
            storePassword = key.getProperty("storePassword")
            keyAlias = key.getProperty("keyAlias")
            keyPassword = key.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            // Without that key, the build fails. It must not fall back to the debug key: Android
            // refuses such an update, and uninstalling the app first deletes the journal.
            signingConfig = signingConfigs.getByName("release")
        }
        // The others are an app of their own, next to the one with the real journal. When Android
        // refuses an update, `flutter run` uninstalls the app and tries again.
        configureEach {
            if (name != "release") {
                applicationIdSuffix = ".debug"
                manifestPlaceholders["appName"] = "Privatium debug"
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Signs in to Google, for the sync through Google Drive. See Packages in the README.
    implementation("com.google.android.gms:play-services-auth:22.0.0")
}

flutter {
    source = "../.."
}
