// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Set only by tools/build-test-apk.sh: the build for testers, which stands on a
// phone beside the later release (docs/TEST_BUILD.md, D-021).
val isTestBuild = providers.gradleProperty("macromambaTestBuild").isPresent

android {
    namespace = "io.github.vondor.macromamba"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The first is permanent after the first release. The test version keeps
        // the id it has on phones, or it could not update itself there (D-015).
        applicationId =
            if (isTestBuild) "io.github.vondor.macromamba.test" else "de.serpentsoftware.macromamba"
        manifestPlaceholders["appName"] = if (isTestBuild) "Macromamba Test" else "Macromamba"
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
            // It is not a key to hand out with: tools/sign-test-apk.sh puts the
            // test key in its place, and the release key comes with step M8.6
            // of docs/BUILD_PLAN.md.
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
