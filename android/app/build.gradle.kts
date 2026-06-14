// ==========================
// build.gradle.kts
// ==========================
import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("com.google.gms.google-services") // Firebase plugin
    id("dev.flutter.flutter-gradle-plugin")
}

// ==========================
// Load keystore safely
// ==========================
val keystorePropertiesFile = File("${rootDir}/key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.example.fire_response_app"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.example.fire_response_app"
        minSdk = flutter.minSdkVersion // CRITICAL: Must be 21 for Flutter and Firebase
        targetSdk = 36
        versionCode = 2
        versionName = "1.0.0"
        multiDexEnabled = true
        vectorDrawables.useSupportLibrary = true
        
        // Add for Firebase authentication redirect
        manifestPlaceholders["authRedirectScheme"] = "com.example.fire_response_app"
    }

    // ==========================
    // Signing configuration
    // ==========================
    signingConfigs {
        create("release") {
            if (keystoreProperties.isNotEmpty()) {
                storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
                storePassword = keystoreProperties["storePassword"] as String?
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
            } else {
                println("⚠️ Warning: key.properties not found, skipping release signing.")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
        debug {
            isMinifyEnabled = false
            applicationIdSuffix = ".debug"
        }
    }

    // ==========================
    // Java & Kotlin options
    // ==========================
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true // Enables Java 8+ features
    }

    kotlinOptions {
        jvmTarget = "11"
    }

    // ==========================
    // Build features
    // ==========================
    buildFeatures {
        viewBinding = true
        buildConfig = true
        // REMOVE dataBinding = true (not needed for Flutter)
    }

    // ==========================
    // Packaging options
    // ==========================
    packaging {
        resources.excludes += setOf(
            "META-INF/LICENSE",
            "META-INF/LICENSE.txt",
            "META-INF/NOTICE",
            "META-INF/NOTICE.txt",
            "META-INF/DEPENDENCIES",
            "META-INF/*.kotlin_module",
            "kotlin/**",
            "kotlinx/**",
            "**/*.kotlin_builtins",
            "**/*.kotlin_module",
            "META-INF/AL2.0",
            "META-INF/LGPL2.1",
            "DebugProbesKt.bin"
        )
    }
}

// ==========================
// Dependencies (SIMPLIFIED - Only what's needed)
// ==========================
dependencies {
    // ✅ Firebase BOM (Bill of Materials)
    implementation(platform("com.google.firebase:firebase-bom:34.4.0"))
    implementation("com.google.firebase:firebase-analytics")
    implementation("com.google.firebase:firebase-auth")
    implementation("com.google.firebase:firebase-database")
    implementation("com.google.firebase:firebase-storage")
    
    // ✅ Essential AndroidX libraries
    implementation("androidx.core:core-ktx:1.12.0")
    implementation("androidx.appcompat:appcompat:1.6.1")
    
    // ✅ MultiDex for large apps
    implementation("androidx.multidex:multidex:2.0.1")
    
    // ✅ Java 8+ desugaring
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// ==========================
// Flutter source
// ==========================
flutter {
    source = "../.."
}

