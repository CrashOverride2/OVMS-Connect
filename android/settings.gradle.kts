pluginManagement {
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        file("local.properties").inputStream().use { properties.load(it) }
        val flutterSdkPath = properties.getProperty("flutter.sdk")
        require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
        flutterSdkPath
    }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }

    // maplibre_android (0.3.6+) applies
    // ktlint through a version-less `plugins { id("org.jlleitschuh.gradle.ktlint") }`
    // block and fails with "Plugin [id: 'org.jlleitschuh.gradle.ktlint'] was not found"
    // unless the version is declared here. Nothing applies
    // ktlint to this project, and its tasks only hang off `check`, which the app
    // never runs. Remove once maplibre pins a version upstream.
    plugins {
        id("org.jlleitschuh.gradle.ktlint") version "14.2.0"
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.5.3" apply false
    id("org.jetbrains.kotlin.android") version "2.4.0" apply false
    id("org.gradle.toolchains.foojay-resolver-convention") version "0.10.0"
}

include(":app")
