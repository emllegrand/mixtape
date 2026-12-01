import java.net.HttpURLConnection
import java.net.URI
import java.security.MessageDigest
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties and the keystore stay out of Git.
// Without them, the release is signed with the debug key (enough to try it out).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keystorePropertiesFile.exists()
if (hasReleaseKey) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

// yt-dlp of the `play` flavor: version and checksum pinned in ytdlp.properties.
val ytdlp = Properties().apply { file("ytdlp.properties").inputStream().use { load(it) } }
val ytdlpVersion: String = ytdlp.getProperty("version")
val ytdlpSha256: String = ytdlp.getProperty("sha256")

android {
    namespace = "com.intee.mixtape"
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.intee.mixtape"
        // Android 14: first version with user-initiated data transfers.
        minSdk = maxOf(flutter.minSdkVersion, 34)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildFeatures { buildConfig = true }

    // Two flavors of the same code. `full`: all sites, yt-dlp updates itself,
    // distributed as an APK. `play`: YouTube refused, yt-dlp pinned to the shipped version.
    flavorDimensions += "canal"
    productFlavors {
        create("full") {
            dimension = "canal"
            buildConfigField("boolean", "BLOCK_YOUTUBE", "false")
            buildConfigField("boolean", "YTDLP_UPDATE", "true")
            // The library's own, replaced right away by the automatic update.
            buildConfigField("String", "YTDLP_BUNDLED", "\"\"")
        }
        create("play") {
            dimension = "canal"
            applicationIdSuffix = ".play"
            buildConfigField("boolean", "BLOCK_YOUTUBE", "true")
            buildConfigField("boolean", "YTDLP_UPDATE", "false")
            // The one the APK ships (see fetchYtDlp below), put back after each app update.
            buildConfigField("String", "YTDLP_BUNDLED", "\"$ytdlpVersion\"")
        }
    }

    packaging {
        jniLibs {
            // Embedded yt-dlp runs its binaries from the native libraries folder.
            useLegacyPackaging = true
            // 64-bit phones only: the other architectures weigh 100 MB more.
            excludes += listOf("lib/x86/**", "lib/x86_64/**", "lib/armeabi-v7a/**")
        }
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = rootProject.file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            // Same key as the release: one installs over the other without
            // uninstalling, so without losing the library. The debug build is the
            // only one whose files adb can read (run-as).
            if (hasReleaseKey) signingConfig = signingConfigs.getByName("release")
        }
        release {
            // Code shrinking: the exclusions for embedded yt-dlp are in proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Direct share shortcuts (ShortcutManagerCompat).
    implementation("androidx.core:core-ktx:1.19.1")
    // Embedded Python, yt-dlp and FFmpeg (GPL-3).
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")
}

flutter {
    source = "../.."
}

/**
 * Downloads the yt-dlp from ytdlp.properties, checks its checksum, and puts it
 * in as the `raw/ytdlp` resource. An app resource overrides the one with the same
 * name in youtubedl-android: that way the `play` flavor ships this yt-dlp instead
 * of the library's. The file is kept in the Gradle cache, outside the repo, so
 * that it is not downloaded again on every build.
 */
abstract class FetchYtDlp : DefaultTask() {
    @get:Input abstract val version: Property<String>
    @get:Input abstract val sha256: Property<String>
    @get:Internal abstract val cacheDir: DirectoryProperty
    @get:OutputDirectory abstract val outputDir: DirectoryProperty

    @TaskAction
    fun fetch() {
        val expected = sha256.get().lowercase()
        val cached = cacheDir.file("yt-dlp-${version.get()}").get().asFile
        if (!cached.exists() || hash(cached) != expected) {
            cached.parentFile.mkdirs()
            val partial = File(cached.parentFile, cached.name + ".part")
            val url = "https://github.com/yt-dlp/yt-dlp/releases/download/${version.get()}/yt-dlp"
            val connection = URI(url).toURL().openConnection() as HttpURLConnection
            connection.connectTimeout = 30_000
            connection.readTimeout = 60_000
            connection.setRequestProperty("User-Agent", "mixtape-build")
            connection.inputStream.use { input -> partial.outputStream().use { input.copyTo(it) } }
            val actual = hash(partial)
            if (actual != expected) {
                partial.delete()
                throw GradleException("yt-dlp ${version.get()}: checksum $actual, expected $expected")
            }
            partial.copyTo(cached, overwrite = true)
            partial.delete()
        }
        val target = outputDir.file("raw/ytdlp").get().asFile
        target.parentFile.mkdirs()
        cached.copyTo(target, overwrite = true)
    }

    private fun hash(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(1 shl 16)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}

androidComponents {
    onVariants(selector().withFlavor("canal" to "play")) { variant ->
        val name = variant.name.replaceFirstChar { it.uppercase() }
        val fetch = tasks.register<FetchYtDlp>("fetchYtDlp$name") {
            version.set(ytdlpVersion)
            sha256.set(ytdlpSha256)
            cacheDir.set(File(gradle.gradleUserHomeDir, "caches/mixtape-ytdlp"))
        }
        variant.sources.res?.addGeneratedSourceDirectory(fetch, FetchYtDlp::outputDir)
    }
}
