pluginManagement {
    val flutterSdkPath =
        run {
            // local.properties is gitignored and absent on a fresh CI
            // checkout until the Flutter tool creates it, so fall back to
            // FLUTTER_ROOT (set by CI Flutter setup) instead of crashing
            // settings evaluation (e.g. during `gradle wrapper`).
            val localProperties = file("local.properties")
            val fromProperties =
                if (localProperties.exists()) {
                    val properties = java.util.Properties()
                    localProperties.inputStream().use { properties.load(it) }
                    properties.getProperty("flutter.sdk")
                } else {
                    null
                }
            val flutterSdkPath = fromProperties ?: System.getenv("FLUTTER_ROOT")
            require(flutterSdkPath != null) {
                "flutter.sdk not set in local.properties and FLUTTER_ROOT not set"
            }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
