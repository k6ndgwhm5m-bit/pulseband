import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // After the Android and Kotlin plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The real key when one is set up (key.properties, or the same variables Pip's
// android/app/build.gradle.kts reads), otherwise the debug key.
val key = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun signing(name: String, env: String): String? =
    (key.getProperty(name) ?: System.getenv(env))?.takeIf { it.isNotBlank() }
val store = signing("storeFile", "ANDROID_KEYSTORE_PATH")

android {
    namespace = "io.github.k6ndgwhm5m_bit.piptrainer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // The buddy's camera and voice, shared with Pip.
    sourceSets.getByName("main").java.srcDir("../../../android/app/src/buddy/kotlin")

    compileOptions {
        // Required by flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "io.github.k6ndgwhm5m_bit.piptrainer"
        minSdk = maxOf(26, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (store != null) {
            create("release") {
                storeFile = file(store)
                storePassword = signing("storePassword", "ANDROID_KEYSTORE_PASSWORD")
                keyAlias = signing("keyAlias", "ANDROID_KEY_ALIAS")
                keyPassword = signing("keyPassword", "ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (store != null) "release" else "debug")
        }
    }
}

flutter {
    source = "../.."
}

// Same versions as android/app/build.gradle.kts.
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.camera:camera-camera2:1.6.1")
    implementation("androidx.camera:camera-lifecycle:1.6.1")
    implementation("androidx.camera:camera-view:1.6.1")
    implementation("com.google.mlkit:pose-detection:18.0.0-beta5")
}
