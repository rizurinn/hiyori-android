plugins {
    id("com.android.application") version "9.3.1" apply false
}

// Flutter adds its engine repository at project level. Keep Android and Kotlin
// artifacts available there as well because settings use PREFER_PROJECT.
allprojects {
    repositories {
        google()
        mavenCentral()
        maven(url = "https://storage.googleapis.com/download.flutter.io")
    }
}
