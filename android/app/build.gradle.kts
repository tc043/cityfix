import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key for release builds. README.md says how to make this file. Git ignores it.
val keyFile = rootProject.file("key.properties")
val key = Properties().apply { if (keyFile.exists()) keyFile.inputStream().use { load(it) } }

// To try a release build without a key: CITYFIX_DEBUG_KEY=1 flutter build apk
val debugKey = System.getenv("CITYFIX_DEBUG_KEY") == "1"

android {
    namespace = "io.github.tc043.cityfix"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Never change it: to a phone, another ID is another app. docs/decisions.md, D-17.
        applicationId = "io.github.tc043.cityfix"
        minSdk = flutter.minSdkVersion
        // From 37 on, the app has to ask before it reaches a server in the local network.
        // docs/decisions.md, D-14.
        targetSdk = flutter.targetSdkVersion
        // Both come from pubspec.yaml.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyFile.exists()) {
            create("release") {
                fun setting(name: String) =
                    key.getProperty(name) ?: throw GradleException("There is no $name in $keyFile.")
                storeFile = rootProject.file(setting("storeFile"))
                storePassword = setting("storePassword")
                keyAlias = setting("keyAlias")
                keyPassword = setting("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                when {
                    debugKey -> signingConfigs.getByName("debug")
                    keyFile.exists() -> signingConfigs.getByName("release")
                    else -> null
                }
        }
    }
}

// Everyone has a debug key. An app signed with one can't be updated with the real key later.
if (!keyFile.exists() && !debugKey) {
    tasks.matching { it.name == "preReleaseBuild" }.configureEach {
        doFirst {
            throw GradleException(
                "There is no key to sign a release with. Make android/key.properties, as README.md " +
                    "says, or set CITYFIX_DEBUG_KEY=1 to try this build on your own phone.",
            )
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
