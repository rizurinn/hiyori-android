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
        versionCode = 13
        versionName = "0.7.0-alpha07"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        vectorDrawables.useSupportLibrary = true
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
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
}
