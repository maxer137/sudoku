import org.gradle.process.ExecOperations
import javax.inject.Inject

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.maxer137.sudoku"
    compileSdk {
        version = release(37)
    }

    // Links the Rust code. Keep this at 28 or higher, for devices with memory pages of 16 KB.
    ndkVersion = "30.0.16248370"

    defaultConfig {
        applicationId = "com.maxer137.sudoku"
        minSdk = 24
        targetSdk = 37
        versionCode = 2
        versionName = "1.1"

        // The ones that the core is built for. JNA comes with a few more.
        ndk { abiFilters += listOf("arm64-v8a", "armeabi-v7a", "x86", "x86_64") }

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    buildTypes {
        release {
            optimization {
                enable = true
            }
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
    buildFeatures {
        compose = true
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(variantOf(libs.jna) { artifactType("aar") })
    testImplementation(libs.junit)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.espresso.core)
    androidTestImplementation(libs.androidx.junit)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
    debugImplementation(libs.androidx.compose.ui.tooling)
}

/** Compiles the core for every kind of processor that Android runs on. */
abstract class BuildCore @Inject constructor(private val exec: ExecOperations) : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val sources: ConfigurableFileCollection

    @get:Internal
    abstract val workspace: DirectoryProperty

    @get:Internal
    abstract val ndk: DirectoryProperty

    @get:Input
    abstract val minSdk: Property<Int>

    @get:OutputDirectory
    abstract val output: DirectoryProperty

    @TaskAction
    fun build() {
        val host = if (System.getProperty("os.name").startsWith("Mac")) "darwin-x86_64" else "linux-x86_64"
        val compilers = ndk.dir("toolchains/llvm/prebuilt/$host/bin").get()
        // Name of the processor for Android, for Rust and for the compiler.
        val targets = listOf(
            Triple("arm64-v8a", "aarch64-linux-android", "aarch64-linux-android"),
            Triple("armeabi-v7a", "armv7-linux-androideabi", "armv7a-linux-androideabi"),
            Triple("x86", "i686-linux-android", "i686-linux-android"),
            Triple("x86_64", "x86_64-linux-android", "x86_64-linux-android"),
        )
        exec.exec {
            workingDir(workspace)
            commandLine("cargo", "build", "--release", "--locked", "--package", "sudoku-core")
            targets.forEach { (_, rust, compiler) ->
                args("--target", rust)
                environment(
                    "CARGO_TARGET_${rust.uppercase().replace('-', '_')}_LINKER",
                    compilers.file("$compiler${minSdk.get()}-clang").asFile.path,
                )
            }
        }
        targets.forEach { (android, rust, _) ->
            workspace.file("target/$rust/release/libsudoku_core.so").get().asFile
                .copyTo(output.file("$android/libsudoku_core.so").get().asFile, overwrite = true)
        }
    }
}

/** Generates the Kotlin code to use the core with. */
abstract class GenerateBindings @Inject constructor(private val exec: ExecOperations) : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val sources: ConfigurableFileCollection

    @get:Internal
    abstract val workspace: DirectoryProperty

    @get:OutputDirectory
    abstract val output: DirectoryProperty

    @TaskAction
    fun generate() {
        val extension = if (System.getProperty("os.name").startsWith("Mac")) "dylib" else "so"
        exec.exec {
            workingDir(workspace)
            commandLine("cargo", "build", "--locked", "--package", "sudoku-core")
        }
        exec.exec {
            workingDir(workspace)
            commandLine("cargo", "run", "--locked", "--package", "uniffi-bindgen", "--", "generate")
            args("--library", "target/debug/libsudoku_core.$extension", "--language", "kotlin", "--no-format")
            args("--out-dir", output.get().asFile.path)
        }
    }
}

val rust = rootProject.layout.projectDirectory.dir("..")
val rustSources = files(
    rust.file("Cargo.toml"),
    rust.file("Cargo.lock"),
    rust.dir("core"),
)

val buildCore = tasks.register<BuildCore>("buildCore") {
    description = "Compiles the Rust core for Android."
    sources.from(rustSources)
    workspace.set(rust)
    ndk.set(androidComponents.sdkComponents.ndkDirectory)
    minSdk.set(android.defaultConfig.minSdk)
}

val generateBindings = tasks.register<GenerateBindings>("generateBindings") {
    description = "Generates the Kotlin code to use the Rust core with."
    sources.from(rustSources)
    workspace.set(rust)
    // Cargo can only do one thing at a time.
    mustRunAfter(buildCore)
}

androidComponents.onVariants { variant ->
    variant.sources.jniLibs?.addGeneratedSourceDirectory(buildCore, BuildCore::output)
    variant.sources.kotlin?.addGeneratedSourceDirectory(generateBindings, GenerateBindings::output)
}
