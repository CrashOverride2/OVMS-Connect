import java.util.Properties
import java.io.FileInputStream
import java.io.File

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

fun localPropertiesFile(filename: String = "local.properties"): File {
    return File(rootProject.projectDir, filename)
}

fun loadLocalProperties(filename: String = "local.properties"): Properties {
    val properties = Properties()
    val localPropertiesFile = localPropertiesFile(filename)
    if (localPropertiesFile.exists()) {
        FileInputStream(localPropertiesFile).use { properties.load(it) }
    }
    return properties
}

val localProps = loadLocalProperties()

// Flutter writes these to local.properties from pubspec.yaml.
val flutterVersionCode: String = localProps.getProperty("flutter.versionCode")
    ?: localProps.getProperty("flutterVersionCode")
    ?: throw GradleException("Version not found in local.properties. Run 'flutter pub get' first.")
val flutterVersionName: String = localProps.getProperty("flutter.versionName")
    ?: localProps.getProperty("flutterVersionName")
    ?: throw GradleException("Version not found in local.properties. Run 'flutter pub get' first.")
val compileSdkVersionFromProperties: String? = localProps.getProperty("compileSdkVersionFromProperties")

// Gradle property `flutterCompileSdkVersion`, if set.
val flutterCompileSdkVersion: String? by project

// Used as targetSdk only; compileSdk is fixed below.
val sdkVersionString: String = flutterCompileSdkVersion
    ?: compileSdkVersionFromProperties
    ?: "37" // Fallback to a sensible default

val intSdkVersion: Int = sdkVersionString.toInt()

// Google Play signing with the maintainer's upload key, which is not in the repository.
// Without key.properties a release would be signed with the debug key, so it is refused unless
// -PallowDebugSignedRelease or OVMS_ALLOW_DEBUG_SIGNED_RELEASE=true asks for it. Debug builds
// and `gradlew help` need no key.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val allowDebugSignedRelease =
    providers.gradleProperty("allowDebugSignedRelease").orNull?.let { it != "false" } == true ||
        providers.environmentVariable("OVMS_ALLOW_DEBUG_SIGNED_RELEASE").orNull == "true"
if (!hasReleaseKeystore) {
    logger.warn(
        "WARNING: android/key.properties not found — release builds would be signed " +
            "with the DEBUG key and are refused unless -PallowDebugSignedRelease is given."
    )
}

fun keystoreProperty(name: String): String =
    keystoreProperties.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("key.properties exists but has no '$name'.")

if (!hasReleaseKeystore && !allowDebugSignedRelease) {
    gradle.taskGraph.whenReady {
        val release = allTasks.filter {
            it.project == project && Regex("^(assemble|bundle|package|sign)Release").containsMatchIn(it.name)
        }
        if (release.isNotEmpty()) {
            throw GradleException(
                "Release build without android/key.properties (${release.joinToString { it.name }}): " +
                    "it would be signed with the debug key. Add key.properties, or pass " +
                    "-PallowDebugSignedRelease (or OVMS_ALLOW_DEBUG_SIGNED_RELEASE=true) to build one anyway."
            )
        }
    }
}

android {
    namespace = "com.CrashOverride.OVMS"
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
    }

    buildFeatures {
        // Widget code gates logging on BuildConfig.DEBUG: vehicle IDs and API responses stay out
        // of release logcat.
        buildConfig = true
    }

    defaultConfig {
        applicationId = "com.CrashOverride.OVMS"
        minSdk = 25
        targetSdk = intSdkVersion
        versionCode = flutterVersionCode.toInt()
        versionName = flutterVersionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperty("keyAlias")
                keyPassword = keystoreProperty("keyPassword")
                storeFile = file(keystoreProperty("storeFile"))
                storePassword = keystoreProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKeystore) "release" else "debug")
            // R8 strips and renames; anything reflected on needs a keep rule in proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

flutter {
    source = "../.."
}

configurations.all {
    // The unifiedpush connector pulls the JVM tink, flutter_secure_storage pulls tink-android.
    // Same classes, so they collide at dex time; tink-android satisfies both.
    exclude(group = "com.google.crypto.tink", module = "tink")

    resolutionStrategy {
        // Never lower below 1.1.1: Glance's repackaged protobuf carries CVE-2024-7254 up to 1.1.0
        // (critical note in the Play SDK Index). home_widget pins 1.1.1 itself from 0.9.2 on; the
        // force guards against its earlier open range "1.+", which resolved to alphas needing AGP 9.1+.
        force("androidx.glance:glance-appwidget:1.1.1")
        force("androidx.glance:glance:1.1.1")
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    // Periodic widget updates.
    implementation("androidx.work:work-runtime-ktx:2.9.0")
}
