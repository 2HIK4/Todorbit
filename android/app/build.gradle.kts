import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val smartImportDefine = project.findProperty("dart-defines")?.toString()?.split(',')
    ?.mapNotNull { runCatching { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }.getOrNull() }
    ?.lastOrNull { it.startsWith("TODORBIT_SMART_IMPORT_ENABLED=") }
val smartImportEnabled = smartImportDefine == "TODORBIT_SMART_IMPORT_ENABLED=true"
val devSigningFile = providers.environmentVariable("TODORBIT_DEV_SIGNING_PROPERTIES")
    .orElse(providers.gradleProperty("todorbitDevSigningProperties"))
    .orNull?.let { file(it) }

android {
    if (project.findProperty("split-per-abi")?.toString() == "true") {
        splits.abi.isUniversalApk = true
        // The universal split otherwise also collects dependency-only 32-bit
        // libraries, although this build supplies engines only for arm64/x64.
        packaging.jniLibs.excludes += setOf("**/armeabi-v7a/**", "**/x86/**")
    }
    namespace = "io.github.hik4.todorbit"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Development Android identity; preserve this and signing identity for upgrades.
        applicationId = "io.github.hik4.todorbit"
        buildConfigField("boolean", "SMART_IMPORT_ENABLED", smartImportEnabled.toString())
        manifestPlaceholders["appLinkScheme"] = "todorbit"
        manifestPlaceholders["smartImportEnabled"] = smartImportEnabled.toString()
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = 36
        testInstrumentationRunner = "io.github.hik4.todorbit.WidgetRenderInstrumentation"
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Dependencies build additional ABIs. Package only architectures that
        // also receive a Flutter engine for this invocation.
        if (project.findProperty("split-per-abi")?.toString() != "true") {
            val abis = mapOf(
                "android-arm" to "armeabi-v7a",
                "android-arm64" to "arm64-v8a",
                "android-x86" to "x86",
                "android-x64" to "x86_64",
            )
            val targets = project.findProperty("target-platform")?.toString()
                ?.split(',') ?: listOf("android-arm64", "android-x64")
            ndk.abiFilters.addAll(targets.map { abis[it] ?: error("Unsupported Android target: $it") })
        }
    }

    buildFeatures { buildConfig = true }
    flavorDimensions += "distribution"
    productFlavors {
        create("github") { dimension = "distribution" }
        create("play") { dimension = "distribution" }
        create("dev") {
            dimension = "distribution"
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appLinkScheme"] = "todorbit-dev"
        }
    }

    sourceSets.getByName("dev") {
        java.srcDir("src/github/kotlin")
        res.srcDir("src/github/res")
    }
    val devKeys = Properties().apply {
        if (devSigningFile?.isFile == true) devSigningFile.inputStream().use { load(it) }
    }
    val keyFile = rootProject.file("key.properties")
    val keys = Properties().apply {
        if (keyFile.exists()) keyFile.inputStream().use { load(it) }
    }
    signingConfigs {
        create("developer") {
            if (devSigningFile?.isFile == true) {
                storeFile = file(devKeys.getProperty("storeFile"))
                storePassword = devKeys.getProperty("storePassword")
                keyAlias = devKeys.getProperty("keyAlias")
                keyPassword = devKeys.getProperty("keyPassword")
            }
        }
        if (keyFile.exists()) create("production") {
            storeFile = file(keys.getProperty("storeFile"))
            storePassword = keys.getProperty("storePassword")
            keyAlias = keys.getProperty("keyAlias")
            keyPassword = keys.getProperty("keyPassword")
        }
    }
    productFlavors.getByName("dev").signingConfig = signingConfigs.getByName("developer")
    if (keyFile.exists()) {
        for (flavor in listOf("github", "play")) {
            productFlavors.getByName(flavor).signingConfig = signingConfigs.getByName("production")
        }
    }
    // Preserve Android's debug signer regardless of the flavor.
    buildTypes.getByName("debug").signingConfig = signingConfigs.getByName("debug")
}

// A release without credentials stays unsigned. Never silently use debug keys.
tasks.configureEach {
    if (name.startsWith("validateSigning") && name.endsWith("Release")) {
        doFirst {
            if (name == "validateSigningDevRelease") {
                require(devSigningFile?.isFile == true) {
                    "Todorbit Dev requires a separate signing properties file."
                }
            } else {
                require(rootProject.file("key.properties").exists()) {
                    "Production release requires android/key.properties."
                }
            }
        }
    }
}

gradle.taskGraph.whenReady {
    val releaseTasks = allTasks.filter {
        (it.name.startsWith("assemble") || it.name.startsWith("bundle") || it.name.startsWith("package")) &&
            it.name.endsWith("Release")
    }
    if (releaseTasks.any { "DevRelease" in it.name }) {
        require(devSigningFile?.isFile == true) { "Dev Release requires a durable Dev signer." }
    }
    if (releaseTasks.any { "GithubRelease" in it.name || "PlayRelease" in it.name }) {
        require(rootProject.file("key.properties").isFile) { "Public Release requires the production signer." }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    implementation("com.google.android.gms:play-services-auth:22.0.0")
    implementation("androidx.core:core:1.17.0")
    "githubImplementation"("com.android.tools.build:apksig:9.1.0")
    "devImplementation"("com.android.tools.build:apksig:9.1.0")
}
