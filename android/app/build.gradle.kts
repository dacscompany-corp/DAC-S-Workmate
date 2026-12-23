import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// News alerts need the company's Firebase project. Without its file the app
// still builds and runs: reminders work, news is off (README, Phone alerts).
if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")

/**
 * The upload key, when this machine holds it. Kept in android/keystore.properties
 * (gitignored) pointing at a .jks OUTSIDE the repo: an upload key in git lets
 * anyone ship an update every installed phone accepts as genuine.
 * Absent is supported for debug builds and tests; a release refuses to build.
 */
val keystorePropertiesFile = rootProject.file("keystore.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) FileInputStream(keystorePropertiesFile).use { load(it) }
}

android {
    namespace = "com.dacs.workmate"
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
        applicationId = "com.dacs.workmate"
        // Construction workers are on cheap, older phones -- same floor as DACS Attendance.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // From pubspec `version: name+code`. The code is ALSO a server gate
        // (0082): WorkMate must be >= 1000, every release must raise it.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "DAC'S WorkMate"

    }

    // Workers' phones are ARM. The x86_64 copy of the engine (~18 MB) only serves
    // emulators and pushed the universal release APK to 50.7 MB, against the 50 MB
    // `app-releases` bucket limit. Excluded at packaging (Flutter's plugin overrides
    // ndk.abiFilters). Still ONE APK with ONE versionCode -- never split per ABI:
    // that rewrites versionCode and the server then refuses those phones.
    packaging {
        jniLibs {
            excludes += "lib/x86_64/**"
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // Installs beside the real app, so a test build never replaces a worker's install.
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appLabel"] = "WorkMate debug"
        }
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // FileProvider, for handing the verified update APK to the system installer.
    implementation("androidx.core:core-ktx:1.13.1")
    // Fresh fused fixes with mock detection (AttendanceBridge.currentFix).
    implementation("com.google.android.gms:play-services-location:21.3.0")
    // EXIF rotation + mirror of front-camera captures (PhotoPreparer).
    implementation("androidx.exifinterface:exifinterface:1.3.7")
    // News alerts (NewsService). No Analytics.
    implementation(platform("com.google.firebase:firebase-bom:35.1.0"))
    implementation("com.google.firebase:firebase-messaging")
    implementation("com.google.firebase:firebase-installations")
    testImplementation("junit:junit:4.13.2")
}

// A release signed with the wrong key (or none) can never update an installed
// WorkMate. Fail loudly instead of producing one.
gradle.taskGraph.whenReady {
    if (!keystorePropertiesFile.exists() && allTasks.any { it.name.contains("Release") }) {
        throw GradleException(
            "keystore.properties is missing: refusing to build a WorkMate release with no upload key. See README.md."
        )
    }
}
