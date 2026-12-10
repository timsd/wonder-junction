import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.alive.wonderjunction"
    compileSdk = maxOf(flutter.compileSdkVersion, 35)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Aligned with ALIVE-NG Play Store namespace.
        applicationId = "com.alive.wonderjunction"
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = maxOf(flutter.targetSdkVersion, 35)
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        ndk {
            abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a", "x86_64"))
        }
    }

    packaging {
        jniLibs {
            // Uncompressed, 16 KB page-size aligned native libraries for Android 15+ Play Store policy.
            useLegacyPackaging = false
        }
    }

    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    } else {
        val env = System.getenv()
        if (env["ANDROID_STORE_FILE"] != null) {
            keystoreProperties.setProperty("storeFile", env["ANDROID_STORE_FILE"])
        }
        if (env["ANDROID_STORE_PASSWORD"] != null) {
            keystoreProperties.setProperty("storePassword", env["ANDROID_STORE_PASSWORD"])
        }
        if (env["ANDROID_KEY_ALIAS"] != null) {
            keystoreProperties.setProperty("keyAlias", env["ANDROID_KEY_ALIAS"])
        }
        if (env["ANDROID_KEY_PASSWORD"] != null) {
            keystoreProperties.setProperty("keyPassword", env["ANDROID_KEY_PASSWORD"])
        }
    }

    signingConfigs {
        create("release") {
            val storeFilePath = keystoreProperties.getProperty("storeFile")
            if (storeFilePath != null) {
                storeFile = rootProject.projectDir.parentFile.resolve(storeFilePath)
            }
            storePassword = keystoreProperties.getProperty("storePassword")
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            enableV1Signing = true
            enableV2Signing = true
        }
    }

    buildTypes {
        release {
            val hasSigning = keystoreProperties.getProperty("storeFile") != null
            if (!hasSigning) {
                throw org.gradle.api.GradleException(
                    "Release signing missing! Provide android/key.properties or ANDROID_STORE_* env vars."
                )
            }
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            ndk {
                debugSymbolLevel = "SYMBOL_TABLE"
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
    implementation("androidx.activity:activity-ktx:1.10.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
