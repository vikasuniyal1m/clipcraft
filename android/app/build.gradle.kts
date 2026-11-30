import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    // TEMP: disabled until a google-services.json is registered for com.clipkit.editor
    // in the Firebase console (old config was for com.example.flutter_starter_kit).
    // Re-enable both lines below once the new google-services.json is in place.
    // id("com.google.gms.google-services")
    // id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.clipkit.editor"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.clipkit.editor"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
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
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // Never ship a release binary signed with the debug key.
                if (gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }) {
                    throw GradleException(
                        "android/key.properties is missing: refusing to sign a release build with the debug key.",
                    )
                }
                signingConfigs.getByName("debug")
            }
            // Strips unused code/resources (R8) — shrinks the final APK/AAB
            // on top of the ffmpeg flavor swap above.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// ffmpeg_kit_flutter_new pulls in ffmpeg-kit-full-gpl by default, which bundles
// every codec/filter and bloats the app by ~150MB across ABIs. Swap it for the
// min-gpl flavor (still has the GPL x264/x265 encoders needed for export) to
// keep the build lean.
configurations.all {
    exclude(group = "com.antonkarpenko", module = "ffmpeg-kit-full-gpl")
    // google_mlkit_object_detection pulls in an old firebase-iid transitive
    // dependency whose FirebaseInstanceIdReceiver class now duplicates one
    // already shipped by our own (newer) firebase_messaging plugin —
    // firebase-iid is deprecated/superseded by firebase-messaging anyway,
    // so dropping it entirely is safe.
    exclude(group = "com.google.firebase", module = "firebase-iid")
}

dependencies {
    implementation("com.antonkarpenko:ffmpeg-kit-min-gpl:2.2.1")
}

flutter {
    source = "../.."
}
