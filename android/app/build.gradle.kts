import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// The iOS app's version is this one's too: project.yml has it.
val appVersion = Regex("""MARKETING_VERSION: "([\d.]+)"""").find(rootDir.resolve("../project.yml").readText())!!.groupValues[1]
val appVersionCode = appVersion.split(".").map(String::toInt).let { (major, minor, patch) -> major * 10000 + minor * 100 + patch }

val dictionary = rootDir.resolve("../core/words/dict.db")

android {
    namespace = "au.com.sharpblue.futz"
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    defaultConfig {
        applicationId = "au.com.sharpblue.futz"
        // scripts/build-rust-android.sh builds the engine for this one too.
        minSdk = 29
        targetSdk = 36
        versionCode = appVersionCode
        versionName = appVersion
        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    // As the other apps: key.properties (not in git) says how to sign a
    // release. Without it, a release is signed with the debug key.
    val keys = rootProject.file("key.properties").takeIf { it.exists() }
        ?.let { file -> Properties().apply { file.inputStream().use(::load) } }
    if (keys != null) {
        signingConfigs.create("release") {
            keyAlias = keys.getProperty("keyAlias")
            keyPassword = keys.getProperty("keyPassword")
            storeFile = file(keys.getProperty("storeFile"))
            storePassword = keys.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.getByName(if (keys != null) "release" else "debug")
        }
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    packaging.resources.excludes += setOf("META-INF/versions/9/OSGI-INF/**", "META-INF/{AL2.0,LGPL2.1}")
    // Bouncy Castle's licence, once: each of its libraries has it.
    packaging.resources.pickFirsts += "META-INF/LICENSE.md"
    testOptions.unitTests {
        isReturnDefaultValues = true
        all {
            it.dependsOn("buildRustHost")
            it.systemProperty("java.library.path", layout.buildDirectory.dir("rust-host/host").get().asFile.path)
            it.systemProperty("futz.dictionary", dictionary.path)
            // The simulator with the iOS app on it for MatchInteropTest to play.
            System.getenv("FUTZ_INTEROP")?.let { at -> it.systemProperty("futz.interop", at) }
        }
    }
}

kotlin { compilerOptions { jvmTarget = JvmTarget.JVM_17 } }

/** Runs scripts/build-rust-android.sh for `abis`, into [output]. */
abstract class BuildRust @Inject constructor(private val exec: ExecOperations) : DefaultTask() {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val sources: ConfigurableFileCollection
    @get:Input abstract val abis: ListProperty<String>
    @get:Internal abstract val ndk: DirectoryProperty
    @get:Internal abstract val script: RegularFileProperty
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction
    fun build() {
        exec.exec {
            commandLine(listOf(script.get().asFile.path, output.get().asFile.path) + abis.get())
            ndk.orNull?.let { environment("ANDROID_NDK_HOME", it.asFile.path) }
        }
    }
}

fun BuildRust.engine() {
    val repo = rootDir.resolve("..")
    script.set(repo.resolve("scripts/build-rust-android.sh"))
    sources.from(script, repo.resolve("core/Cargo.toml"), repo.resolve("core/Cargo.lock"),
        fileTree(repo.resolve("core/src")), fileTree(repo.resolve("core/bank")))
}

val buildRust = tasks.register<BuildRust>("buildRust") {
    engine()
    abis.set(listOf("arm64-v8a", "x86_64"))
    ndk.set(androidComponents.sdkComponents.ndkDirectory)
}
tasks.register<BuildRust>("buildRustHost") {
    engine()
    abis.set(listOf("host"))
    output.set(layout.buildDirectory.dir("rust-host"))
}

/** The dictionary, as an asset. Not in git, so a build may be without it: then Anagrams says so. */
abstract class CopyDictionary : DefaultTask() {
    @get:InputFiles @get:PathSensitive(PathSensitivity.NONE) abstract val dictionary: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction
    fun copy() {
        val folder = output.get().asFile
        folder.deleteRecursively()
        folder.mkdirs()
        val file = dictionary.singleFile
        if (file.exists()) file.copyTo(folder.resolve("dict.db"))
        else logger.warn("No core/words/dict.db: this build has no Anagrams. tools/fetch-dictionary.sh fetches it.")
    }
}
val copyDictionary = tasks.register<CopyDictionary>("copyDictionary") { this.dictionary.from(project.files(rootDir.resolve("../core/words/dict.db"))) }

androidComponents.onVariants { variant ->
    variant.sources.jniLibs?.addGeneratedSourceDirectory(buildRust, BuildRust::output)
    variant.sources.assets?.addGeneratedSourceDirectory(copyDictionary, CopyDictionary::output)
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.06.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended:1.7.8")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.core:core-ktx:1.18.0")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.10.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    // Reading a Sudoku off a page: the camera with a page finder, and the digits.
    implementation("com.google.android.gms:play-services-mlkit-document-scanner:16.0.0")
    implementation("com.google.mlkit:text-recognition:16.0.1")
    // Head to Head speaks TLS with a shared key, as the iOS app does. Android's own TLS hasn't its cipher.
    implementation("org.bouncycastle:bctls-jdk18on:1.87")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.11.0")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
}
