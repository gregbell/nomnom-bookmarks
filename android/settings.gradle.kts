pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")

// Gradle wants to write next to every plugin it builds, and the Flutter that Nix
// gives us is read-only. This plugin is part of Flutter, so give Gradle a copy.
// It is only for tests, and Flutter leaves it out of the app that people get.
findProject(":integration_test")?.let { plugin ->
    val copy = rootDir.resolve("../build/integration_test_android")
    plugin.projectDir.copyRecursively(copy, overwrite = true)
    plugin.projectDir = copy
}
