// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.vondor.macromamba"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent after the first release (D-015).
        applicationId = "io.github.vondor.macromamba"
        // Android 7.0 to 16, Flutter 3.50.4's own range, written out so that a
        // Flutter update cannot move it unnoticed. CI starts the app on both.
        minSdk = 24
        targetSdk = 36
        // Set by tools/build-apk.sh from tools/build-version.sh (D-004).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Android's debug key, so that CI can install the release build.
            // It is not a key to publish with: the test key comes with step
            // M2.10, the release key with M8.6 of docs/BUILD_PLAN.md.
            signingConfig = signingConfigs.getByName("debug")
        }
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
