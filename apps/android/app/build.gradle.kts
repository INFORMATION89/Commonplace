plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
}

abstract class PackageEditor : DefaultTask() {
    @get:InputFile
    @get:PathSensitive(PathSensitivity.NONE)
    abstract val html: RegularFileProperty

    @get:OutputDirectory
    abstract val assets: DirectoryProperty

    @TaskAction
    fun packageHtml() {
        val output = assets.file("index.html").get().asFile
        output.parentFile.mkdirs()
        html.get().asFile.copyTo(output, overwrite = true)
    }
}

// Both are produced outside this build; build.ps1 passes them in.
fun input(property: String) = file(
    providers.gradleProperty(property).orNull
        ?: error("Missing -P$property. Build with apps/android/build.ps1."),
)

val nativeDir = input("commonplace.nativeDir")
val pscAar = input("commonplace.pscAar")

android {
    namespace = "org.commonplace.android"
    compileSdk {
        version = release(libs.versions.compileSdk.get().toInt()) {
            minorApiLevel = libs.versions.compileMinor.get().toInt()
        }
    }
    buildToolsVersion = libs.versions.buildTools.get()
    providers.environmentVariable("ANDROID_NDK_HOME").orNull?.let { ndkPath = it }

    defaultConfig {
        applicationId = "org.commonplace.android"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        versionCode = 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        ndk.abiFilters += listOf("arm64-v8a", "x86_64")
    }

    buildTypes {
        getByName("debug") {
            buildConfigField("boolean", "PAGE_EDITOR", "true")
        }

        create("a2") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".a2"
            matchingFallbacks += "debug"
            buildConfigField("boolean", "PAGE_EDITOR", "true")
        }

        create("a1") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".a1"
            matchingFallbacks += "debug"
            // The library preview keeps the plain source box.
            buildConfigField("boolean", "PAGE_EDITOR", "false")
        }

        // Instrumented tests install their own app, so running them can never
        // uninstall (and so erase) the app that holds someone's notes.
        create("instrumented") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".instrumented"
            matchingFallbacks += "debug"
            // Compose tests drive the plain source box; the writing page is a WebView
            // and gets its device checks instead (docs/testing/ANDROID_A2.md).
            buildConfigField("boolean", "PAGE_EDITOR", "false")
        }
    }
    testBuildType = "instrumented"
    // Never shipped: ci/check-backup.sh uses them to test its own check. They
    // exist only when asked for, so no ordinary build can produce them.
    if (providers.gradleProperty("commonplace.backupProbes").isPresent) {
        buildTypes {
            listOf("backupRules", "backupOpen").forEach { name ->
                create(name) {
                    initWith(getByName("debug"))
                    applicationIdSuffix = "." + name.lowercase()
                    matchingFallbacks += "debug"
                }
            }
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true // The app version PSC records.
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        warningsAsErrors = true
        // Versions are pinned on purpose (gradle/libs.versions.toml).
        disable += listOf("GradleDependency", "NewerVersionAvailable", "AndroidGradlePluginVersion")
        // Library code in the PSC package and generated bindings are not ours.
        checkDependencies = false
    }
}

androidComponents.onVariants { variant ->
    checkNotNull(variant.sources.kotlin).addStaticSourceDirectory(nativeDir.resolve("kotlin").path)
    if (variant.name == "a2") {
        checkNotNull(variant.sources.kotlin).addStaticSourceDirectory("src/a1/kotlin")
        checkNotNull(variant.sources.assets).addStaticSourceDirectory("src/a1/assets")
    }
    // The writing page is the app's editor, so every variant carries the shared editor.
    val editor = tasks.register<PackageEditor>("packageEditorAsset${variant.name.replaceFirstChar { it.uppercase() }}") {
        html.set(layout.file(providers.gradleProperty("commonplace.editorAssets").map { directory ->
            file(directory).resolve("index.html")
        }))
    }
    checkNotNull(variant.sources.assets).addGeneratedSourceDirectory(editor, PackageEditor::assets)
    checkNotNull(variant.sources.jniLibs).addStaticSourceDirectory(nativeDir.resolve("jniLibs").path)
}

dependencies {
    val composeBom = platform(libs.compose.bom)
    implementation(composeBom)
    implementation(libs.compose.animation)
    implementation(libs.compose.material3)
    implementation(libs.haze.blur)
    implementation(libs.androidx.webkit)
    implementation(libs.compose.ui)
    implementation(libs.activity.compose)
    implementation(libs.coroutines.android)
    implementation(variantOf(libs.jna) { artifactType("aar") })

    // GitHub sync (docs/PSC_SDK.md). A local package brings no dependencies of
    // its own, so JNA, coroutines and androidx.browser are listed here.
    implementation(files(pscAar))
    implementation(libs.androidx.browser)

    androidTestImplementation(composeBom)
    androidTestImplementation(libs.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.androidx.test.espresso)
    "instrumentedImplementation"(composeBom)
    "instrumentedImplementation"(libs.compose.ui.test.manifest)
}
