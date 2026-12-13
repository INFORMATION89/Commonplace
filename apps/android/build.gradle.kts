plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.compose.compiler) apply false
}

// build.ps1 keeps build output outside the repository.
providers.gradleProperty("commonplace.buildDir").orNull?.let { root ->
    allprojects {
        layout.buildDirectory = file(root).resolve("gradle-build").resolve(name)
    }
}
