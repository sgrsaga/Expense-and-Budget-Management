import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The Google Play upload key, kept out of Git. See "Rules for every change" in the README.
val uploadKey = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

// Only the bundle for Google Play uses the upload key. An APK keeps the debug key, so it can
// still update a copy that was installed over USB.
val forPlay = gradle.startParameter.taskNames.any { it.contains("bundle", ignoreCase = true) }

android {
    namespace = "com.budgetcooler.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent once the app is on Google Play.
        applicationId = "com.budgetcooler.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (uploadKey.isNotEmpty()) {
            create("upload") {
                storeFile = file(uploadKey.getProperty("storeFile"))
                storePassword = uploadKey.getProperty("storePassword")
                keyAlias = uploadKey.getProperty("keyAlias")
                keyPassword = uploadKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (forPlay && uploadKey.isEmpty()) {
                throw GradleException("android/key.properties is missing, so the bundle can't be signed for Google Play.")
            }
            signingConfig = signingConfigs.getByName(if (forPlay) "upload" else "debug")
        }
    }
}

// Keeps a copy of each bundle under its version, such as budget-cooler-1.3.0-15.aab. Flutter
// itself needs the usual name, so that file stays too.
val bundleFolder = layout.buildDirectory.dir("outputs/bundle/release")
val bundleName = "budget-cooler-${flutter.versionName}-${flutter.versionCode}.aab"
tasks.matching { it.name == "bundleRelease" }.configureEach {
    doLast {
        val folder = bundleFolder.get().asFile
        folder.resolve("app-release.aab").copyTo(folder.resolve(bundleName), overwrite = true)
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
