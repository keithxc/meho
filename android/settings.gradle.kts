pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "MehoAndroid"
include(":app")

val externalBuildDir = providers.gradleProperty("mehoBuildDir").orNull
    ?: System.getenv("MEHO_ANDROID_BUILD_DIR")

if (!externalBuildDir.isNullOrBlank()) {
    val rootOut = file(externalBuildDir)
    gradle.beforeProject {
        val target = if (path == ":") rootOut else File(rootOut, path.trimStart(':').replace(':', '/'))
        layout.buildDirectory.set(target)
    }
}
