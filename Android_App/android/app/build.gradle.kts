import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun signingValue(prop: String, env: String): String? =
    (keystoreProperties.getProperty(prop) ?: System.getenv(env))?.takeIf { it.isNotBlank() }

val uploadStoreFile = signingValue("storeFile", "EKLAVYA_UPLOAD_STORE_FILE")
val uploadStorePassword = signingValue("storePassword", "EKLAVYA_UPLOAD_STORE_PASSWORD")
val uploadKeyAlias = signingValue("keyAlias", "EKLAVYA_UPLOAD_KEY_ALIAS")
val uploadKeyPassword = signingValue("keyPassword", "EKLAVYA_UPLOAD_KEY_PASSWORD")
val hasReleaseSigning = listOf(
    uploadStoreFile, uploadStorePassword, uploadKeyAlias, uploadKeyPassword,
).all { it != null }
val allowDebugSigning = project.findProperty("allowDebugSigning") == "true"

android {
    namespace = "ai.eklavya.eklavya_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "ai.eklavya.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(uploadStoreFile!!)
                storePassword = uploadStorePassword
                keyAlias = uploadKeyAlias
                keyPassword = uploadKeyPassword
            }
        }
    }

    buildTypes {
        release {
            when {
                hasReleaseSigning -> signingConfig = signingConfigs.getByName("release")
                allowDebugSigning -> signingConfig = signingConfigs.getByName("debug")
            }
        }
    }
}

gradle.taskGraph.whenReady {
    val releaseTasks = setOf("assembleRelease", "bundleRelease", "packageRelease", "signReleaseBundle")
    if (!hasReleaseSigning && !allowDebugSigning && allTasks.any { it.name in releaseTasks }) {
        throw GradleException(
            "Release signing is not configured. Provide android/key.properties " +
                "(see key.properties.example) or EKLAVYA_UPLOAD_* env vars. " +
                "For local smoke builds only, pass -PallowDebugSigning=true."
        )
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
