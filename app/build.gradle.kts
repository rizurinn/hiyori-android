plugins {
    id("com.android.application")
}

android {
    namespace = "dev.rizurinn.hiyori"
    compileSdk = 36

    defaultConfig {
        applicationId = "dev.rizurinn.hiyori"
        minSdk = 31
        targetSdk = 36
        versionCode = 21
        versionName = "0.8.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        vectorDrawables.useSupportLibrary = true
    }

    // One APK per processor beside the universal one. Debug builds stay a single file.
    splits.abi {
        isEnable = gradle.startParameter.taskNames.any { "Release" in it }
        reset()
        include("arm64-v8a", "armeabi-v7a", "x86_64")
        isUniversalApk = true
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    // Smaller downloads; Android unpacks the libraries once, at install.
    packaging.jniLibs.useLegacyPackaging = true
    packaging.resources.merges += setOf("META-INF/LICENSE.md", "META-INF/NOTICE.md", "META-INF/CONTRIBUTORS.md")
    packaging.resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.media3:media3-exoplayer:1.5.1")
    implementation("androidx.media3:media3-ui:1.5.1")
    implementation("com.atilika.kuromoji:kuromoji-ipadic:0.9.0")
    implementation(project(":flutter"))

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
}
