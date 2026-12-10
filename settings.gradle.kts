pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.PREFER_PROJECT)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "Hiyori"
include(":app")

// Flutter presentation module embedded into the Android host. The generated
// include script is Groovy, so apply it through Gradle's script API from Kotlin DSL.
apply(from = File(settingsDir, "flutter_module/.android/include_flutter.groovy"))
