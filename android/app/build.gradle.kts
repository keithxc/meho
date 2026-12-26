plugins {
    id("com.android.application")
}

android {
    namespace = "com.keithxc.meho"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.keithxc.meho"
        minSdk = 26
        targetSdk = 36
        versionCode = 100
        versionName = "0.1.0"
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    buildFeatures {
        buildConfig = true
    }

    buildTypes {
        debug {
            isMinifyEnabled = false
        }
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    val coreJniDir = (project.findProperty("mehoCoreJniDir") as String?)
        ?: System.getenv("MEHO_CORE_ANDROID_JNILIBS")
        ?: ""
    if (coreJniDir.isNotBlank() && file(coreJniDir).isDirectory) {
        sourceSets["main"].jniLibs.directories.add(coreJniDir)
    }

    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
        resources {
            excludes += setOf(
                "META-INF/versions/9/OSGI-INF/MANIFEST.MF",
                "META-INF/LICENSE*",
                "META-INF/NOTICE*"
            )
        }
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
