import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Side-by-side test build: flutter build apk --release -P tactiletest=true
// It installs next to the Play app as com.raadscapes.scssrs.tactile ("8X Tactile"), is signed
// with the debug key, and skips the google-services plugin because google-services.json has no
// client for that package (Dart initializes Firebase from firebase_options.dart instead).
// Default builds are unchanged.
val tactileTest = (project.findProperty("tactiletest") as String?)?.toBoolean() == true

if (!tactileTest) {
    apply(plugin = "com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.raadscapes.scssrs"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    defaultConfig {
        applicationId = "com.raadscapes.scssrs"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "8X"
        if (tactileTest) {
            applicationIdSuffix = ".tactile"
            versionNameSuffix = "-tactile-test"
            manifestPlaceholders["appLabel"] = "8X Tactile"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (tactileTest) "debug" else "release")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}