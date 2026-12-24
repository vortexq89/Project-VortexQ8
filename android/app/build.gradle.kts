import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key that signs a release. Its details come from android/key.properties or
// from the environment. Without them the release gets the debug key, which is
// enough to try the app, but Android then refuses to install an update over it.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun signingValue(name: String, variable: String): String? =
    keyProperties.getProperty(name) ?: System.getenv(variable)?.ifEmpty { null }

android {
    namespace = "com.vortexq8.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.vortexq8.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // The app reads parts of its library, which is compressed already.
    androidResources {
        noCompress += "vxq"
    }

    val keystore = signingValue("storeFile", "ANDROID_KEYSTORE")
    if (keystore != null) {
        signingConfigs.create("release") {
            storeFile = file(keystore)
            storePassword = signingValue("storePassword", "ANDROID_KEYSTORE_PASSWORD")
            keyAlias = signingValue("keyAlias", "ANDROID_KEY_ALIAS")
            keyPassword = signingValue("keyPassword", "ANDROID_KEY_PASSWORD") ?: storePassword
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.getByName(if (keystore != null) "release" else "debug")
            // Small parts of some packages exist for other processors too. With
            // them the app could be installed there, but it would not start.
            ndk {
                abiFilters.clear()
                abiFilters += "arm64-v8a"
            }
        }
    }
}

flutter {
    source = "../.."
}
