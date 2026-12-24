import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

// Signing: reads android/key.properties when present (gitignored, created
// by CI from secrets or locally by Ahmed). No key has been generated yet;
// without it, release builds fall back to debug signing and must not be
// delivered as a signed release.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "dev.ahmed.sarfti"
    compileSdk = 35
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Placeholder applicationId: confirm before first signed release.
        applicationId = "dev.ahmed.sarfti"
        minSdk = 24
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Split APKs, one file per architecture (Ahmed, 2026-12-24):
        // build with `flutter build apk --split-per-abi`. That flag is
        // the single ABI mechanism — do NOT add ndk.abiFilters or
        // packaging jniLibs excludes here, they would defeat splitting.
        // Each output APK must contain only its own ABI under lib/
        // (verified from the final files, locally and in CI).
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    packaging {
        resources {
            excludes += listOf(
                "/META-INF/{AL2.0,LGPL2.1}",
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // FileProvider for handing verified update APKs to the installer.
    implementation("androidx.core:core:1.15.0")
}
