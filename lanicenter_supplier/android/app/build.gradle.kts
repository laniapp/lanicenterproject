import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.lanicenter.supplier"
    buildFeatures {
        compose = true
    }
    compileSdk = maxOf(37, flutter.compileSdkVersion)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications (Java 8+ APIs on older Android).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.lanicenter.supplier"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Use pubspec +N as versionCode for Play (epoch jumps trip Play's
        // "significantly higher version code" release error).
        versionCode = flutter.versionCode
        versionName = "${flutter.versionName}+${flutter.versionCode}"
        multiDexEnabled = true
    }

    // 16KB page-size ready (Honor / Huawei / Samsung / Pixel / Chinese OEMs).
    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Signing applied only when key.properties exists. The hard refuse for
            // missing keys runs on assemble/bundle *Release* tasks (not at config
            // time) so `flutter run` debug is not blocked on USB devices.
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

// Refuse unsigned/debug-signed release artifacts — evaluated only when those tasks run.
afterEvaluate {
    tasks.matching {
        val n = it.name
        n.startsWith("assemble") && n.contains("Release", ignoreCase = true) ||
            n.startsWith("bundle") && n.contains("Release", ignoreCase = true)
    }.configureEach {
        doFirst {
            check(keystorePropertiesFile.exists()) {
                "Missing android/key.properties — refuse debug-signed release APKs."
            }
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("com.google.android.play:integrity:1.4.0")
    implementation("com.google.android.play:app-update:2.1.0")
    implementation(platform("androidx.compose:compose-bom:2025.12.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
}
