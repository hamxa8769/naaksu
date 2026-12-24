import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Push notifications need app/google-services.json from the Firebase console.
// It is not in git (each deployment has its own); without it the app builds
// and runs, just without push.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Release signing (Play Store upload key). android/key.properties points at
// the keystore and holds its passwords; both stay out of git. Without it,
// release builds are signed with the debug key (fine for testing only).
val keystoreProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.naaksu.naaksu"
    compileSdk = 37 // permission_handler needs Android 17 to build against
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true // flutter_local_notifications needs it
    }

    signingConfigs {
        if (keystoreProps.getProperty("storeFile") != null) {
            create("release") {
                storeFile = rootProject.file(keystoreProps.getProperty("storeFile"))
                storePassword = keystoreProps.getProperty("storePassword")
                keyAlias = keystoreProps.getProperty("keyAlias")
                keyPassword = keystoreProps.getProperty("keyPassword")
            }
        }
    }

    defaultConfig {
        // Store id: never change it after the first upload.
        applicationId = "com.naaksu.naaksu"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // The APK from our own server can install its updates (see src/sideload).
    if (project.hasProperty("sideload")) {
        sourceSets.getByName("release").manifest.srcFile("src/sideload/AndroidManifest.xml")
    }

    packaging {
        jniLibs {
            // Our own APK is downloaded whole for every update: keep it small.
            useLegacyPackaging = project.hasProperty("sideload")
            // The AI magic voice is large and needs a fast phone: 64-bit ARM only.
            // Others use the plain voice. The emulator test asks for all.
            if (!project.hasProperty("aiVoiceEverywhere")) {
                for (abi in listOf("armeabi-v7a", "x86", "x86_64")) excludes += "lib/$abi/libonnxruntime*.so"
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            proguardFiles("proguard-rules.pro")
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
    // Magic voice hooks into WebRTC's audio; same version as flutter_webrtc ships.
    compileOnly("io.github.webrtc-sdk:android:150.7871.09")
    // Runs the AI magic voice on the phone.
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.32.0")
}
