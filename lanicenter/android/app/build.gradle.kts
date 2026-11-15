import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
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
    namespace = "com.lanicenter.app"
    // AppFunctions 1.0.0-alpha10+ requires compileSdk 37+.
    compileSdk = maxOf(37, flutter.compileSdkVersion)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    defaultConfig {
        applicationId = "com.lanicenter.app"
        minSdk = flutter.minSdkVersion
        targetSdk = maxOf(36, flutter.targetSdkVersion)
        // Use pubspec +N as versionCode for Play (epoch jumps trip Play's
        // "significantly higher version code" release error). Marketing
        // version for in-app update checks stays name+build in versionName.
        versionCode = flutter.versionCode
        versionName = "${flutter.versionName}+${flutter.versionCode}"
        multiDexEnabled = true
    }

    // direct = website APK (keeps REQUEST_INSTALL_PACKAGES for in-app updater).
    // play = Play AAB (src/play/AndroidManifest.xml strips that permission).
    flavorDimensions += "distribution"
    productFlavors {
        create("direct") {
            dimension = "distribution"
            isDefault = true
        }
        create("play") {
            dimension = "distribution"
        }
    }

    // 16KB page-size devices (Honor / Pixel 8+ / Galaxy S25+ / many Chinese OEMs):
    // native libs must stay uncompressed + zip-aligned. Legacy packaging
    // compresses .so files and Play marks the app incompatible.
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
        debug {
            // The Mac debug keystore SHA is not in Firebase. Every `flutter run`
            // then replaces the upload-signed app and Google returns error 10.
            // Use the upload key when it is present so sign-in keeps working.
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
        release {
            // Release tasks still require the upload keystore. The check lives
            // in taskGraph.whenReady so assembleDebug can run without key.properties.
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

// Configuration of the release build type used to run this check for every
// task, including assembleDebug. Gate it on the requested task graph instead.
gradle.taskGraph.whenReady {
    val releaseRequested = allTasks.any { it.name.contains("Release") }
    if (releaseRequested) {
        check(keystorePropertiesFile.exists()) {
            "Missing android/key.properties — refuse debug-signed release APKs."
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

    // Kyant Backdrop — real liquid-glass sliding tab indicator (Compose).
    implementation("io.github.kyant0:backdrop-android:2.0.1")
    implementation("io.github.kyant0:shapes-android:1.2.1")
    implementation("org.jetbrains.compose.foundation:foundation-android:1.12.0")
    implementation("org.jetbrains.compose.ui:ui-android:1.12.0")
    implementation("org.jetbrains.compose.ui:ui-graphics-android:1.12.0")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.compose.runtime:runtime:1.7.8")
    implementation("androidx.compose.foundation:foundation:1.7.8")
    implementation("androidx.compose.ui:ui:1.7.8")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.savedstate:savedstate-ktx:1.2.1")

    // On-device AI assistants (Gemini / system agents) via Jetpack AppFunctions.
    implementation("androidx.appfunctions:appfunctions:1.0.0-alpha10")
    ksp("androidx.appfunctions:appfunctions-compiler:1.0.0-alpha10")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")

    // Official Qi Payment SDK AARs (drop into android/app/libs/).
    val qiPaymentAar = file("libs/payment-2.0.4.aar")
    val qiEmvAar = file("libs/emv-3ds-sdk-1.1.6.aar")
    if (qiPaymentAar.exists() && qiEmvAar.exists()) {
        implementation(files(qiPaymentAar, qiEmvAar))
        implementation("com.neovisionaries:nv-i18n:1.29")
    }
}

ksp {
    arg("appfunctions:aggregateAppFunctions", "true")
}
