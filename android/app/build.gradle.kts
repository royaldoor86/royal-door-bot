import java.util.Properties
import java.io.File

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "com.royaldoor.live"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    lint {
        checkReleaseBuilds = false
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.royaldoor.live"
        minSdk = maxOf(flutter.minSdkVersion, 24) // Updated to 24 for better 16KB page size support
        targetSdk = 36 // targetSdk 36 لمتطلبات Google Play Console
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        create("release") {
            val keystorePropertiesFile = rootProject.file("key.properties")
            val keystoreProperties = Properties()
            if (keystorePropertiesFile.exists()) {
                keystoreProperties.load(keystorePropertiesFile.inputStream())
            }
            
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            
            val storeFilePath = keystoreProperties.getProperty("storeFile")
            if (storeFilePath != null) {
                storeFile = if (File(storeFilePath).isAbsolute) {
                    file(storeFilePath)
                } else {
                    file("../$storeFilePath")
                }
            }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            val releaseSigningConfig = signingConfigs.findByName("release")
            if (releaseSigningConfig?.storeFile?.exists() == true) {
                signingConfig = releaseSigningConfig
            }
            // If release keystore is missing locally, keep using debug signing for local development.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )

            // Additional optimizations for better performance
            isDebuggable = false
            isJniDebuggable = false

            // R8 optimization settings for better obfuscation and performance
        }
        debug {
            // استخدام مفتاح الإصدار في بيئة التطوير حتى تطابق بصمة Google OAuth المسجلة في Firebase
            val releaseSigningConfig = signingConfigs.findByName("release")
            if (releaseSigningConfig?.storeFile?.exists() == true) {
                signingConfig = releaseSigningConfig
            }
            isDebuggable = true
            isJniDebuggable = false
        }
    }

    bundle {
        language {
            // Ensure a single AAB is produced, not split-per-language, so Flutter tooling can locate it.
            enableSplit = false
        }
    }

    packaging {
        jniLibs {
            pickFirsts.add("lib/arm64-v8a/libaosl.so")
            pickFirsts.add("lib/armeabi-v7a/libaosl.so")
            pickFirsts.add("lib/x86/libaosl.so")
            pickFirsts.add("lib/x86_64/libaosl.so")
            pickFirsts.add("**/libc++_shared.so")
            // حل مشكلة 16KB page size للمكتبات غير المتوافقة
            useLegacyPackaging = false
        }
        resources {
            pickFirsts.add("META-INF/com.android.games.engine.build_fingerprint")
            excludes.add("/META-INF/{AL2.0,LGPL2.1}")
            excludes.add("META-INF/DEPENDENCIES")
            excludes.add("META-INF/LICENSE")
            excludes.add("META-INF/LICENSE.txt")
            excludes.add("META-INF/license.txt")
            excludes.add("META-INF/NOTICE")
            excludes.add("META-INF/NOTICE.txt")
            excludes.add("META-INF/notice.txt")
            excludes.add("META-INF/ASL2.0")
            excludes.add("META-INF/*.kotlin_module")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.multidex:multidex:2.0.1")
    implementation("com.facebook.android:facebook-android-sdk:17.0.2")
    implementation(project(":unityLibrary"))
    implementation(files("../../unityLibrary/unityLibrary/libs/firebase-auth-unity-13.13.0.aar"))
    implementation(files("../../unityLibrary/unityLibrary/libs/firebase-firestore-unity-13.13.0.aar"))
    implementation(files("../../unityLibrary/unityLibrary/libs/firebase-analytics-unity-13.13.0.aar"))
    implementation(files("../../unityLibrary/unityLibrary/libs/firebase-app-unity-13.13.0.aar"))
}

flutter {
    source = "../.."
}

tasks.register("copyApkToFlutter") {
    doLast {
        copy {
            from("build/outputs/apk/debug")
            into("../../build/app/outputs/apk/debug")
            include("*.apk")
        }
        copy {
            from("build/outputs/apk/debug")
            into("../../build/app/outputs/flutter-apk")
            include("*.apk")
        }
    }
}

tasks.whenTaskAdded {
    if (name == "assembleDebug") {
        finalizedBy("copyApkToFlutter")
    }
}

tasks.register<Copy>("copyAabToFlutter") {
    dependsOn("bundleRelease")
    from("build/outputs/bundle/release")
    into("../../build/app/outputs/bundle/release")
    include("*.aab")
}

tasks.whenTaskAdded {
    if (name == "bundleRelease") {
        finalizedBy("copyAabToFlutter")
    }
}
