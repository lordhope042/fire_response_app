// android/build.gradle.kts (Project Level)
buildscript {
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        // Use THESE EXACT VERSIONS for Flutter compatibility
        classpath("com.android.tools.build:gradle:8.1.0")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:1.9.0")
        classpath("com.google.gms:google-services:4.4.0") // Keep only one version
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
        
        // Optional but helpful mirrors
        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
        maven { url = uri("https://jitpack.io") }
    }
}

tasks.register("clean", Delete::class) {
    delete(rootProject.buildDir)
}