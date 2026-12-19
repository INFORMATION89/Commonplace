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
        create("a2") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".a2"
            matchingFallbacks += "debug"
        }

        create("a1") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".a1"
            matchingFallbacks += "debug"
        }

        // Instrumented tests install their own app, so running them can never
        // uninstall (and so erase) the app that holds someone's notes.
        create("instrumented") {
            initWith(getByName("debug"))
            applicationIdSuffix = ".instrumented"
            matchingFallbacks += "debug"
        }
    }
    testBuildType = "instrumented"

    buildFeatures.compose = true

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
        val editor = tasks.register<PackageEditor>("packageA2EditorAsset") {
            html.set(layout.file(providers.gradleProperty("commonplace.editorAssets").map { directory ->
                file(directory).resolve("index.html")
            }))
        }
        checkNotNull(variant.sources.assets).addGeneratedSourceDirectory(editor, PackageEditor::assets)
    }
    checkNotNull(variant.sources.jniLibs).addStaticSourceDirectory(nativeDir.resolve("jniLibs").path)
}

dependencies {
    val composeBom = platform(libs.compose.bom)
    implementation(composeBom)
    implementation(libs.compose.animation)
    implementation(libs.compose.material3)
    implementation(libs.haze.blur)
    "a2Implementation"(libs.androidx.webkit)
    implementation(libs.compose.ui)
    implementation(libs.activity.compose)
    implementation(libs.coroutines.android)
    implementation(variantOf(libs.jna) { artifactType("aar") })

    // Load check only (docs/PSC_SDK.md). Its other dependency, androidx.browser,
    // is for sign-in and is not added until sync needs it.
    implementation(files(pscAar))

    androidTestImplementation(composeBom)
    androidTestImplementation(libs.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.androidx.test.espresso)
    "instrumentedImplementation"(composeBom)
    "instrumentedImplementation"(libs.compose.ui.test.manifest)
}
