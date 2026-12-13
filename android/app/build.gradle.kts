import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// KhÃ³a kÃ½ báº£n phÃ¡t hÃ nh: Ä‘á»c tá»« android/key.properties (chá»§ vÆ°á»n tá»± Ä‘iá»n máº­t kháº©u).
val keystoreProps = Properties()
val keystoreFile = rootProject.file("key.properties")
if (keystoreFile.exists()) {
    keystoreFile.inputStream().use { keystoreProps.load(it) }
}

android {
    namespace = "vn.farmdiary.farmoducer"
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    // NDK Ä‘Ã£ cÃ i trÃªn mÃ¡y build (Flutter máº·c Ä‘á»‹nh Ä‘Ã²i 28.2.13676358).
    ndkVersion = "30.0.16248370"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications cáº§n desugaring (thÃ´ng bÃ¡o háº¹n giá»).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // CÃ¹ng tÃªn gÃ³i vá»›i báº£n Flutter cÅ©: cÃ i Ä‘Ã¨ giá»¯ dá»¯ liá»‡u khi cÃ¹ng khÃ³a kÃ½.
        applicationId = "vn.farmdiary.farmoducer"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val alias = keystoreProps.getProperty("keyAlias")
            val storePass = keystoreProps.getProperty("storePassword")
            val keyPass = keystoreProps.getProperty("keyPassword")
            val path = keystoreProps.getProperty("storeFile")
            if (!alias.isNullOrBlank() && !storePass.isNullOrBlank() &&
                !keyPass.isNullOrBlank() && !path.isNullOrBlank()) {
                keyAlias = alias
                keyPassword = keyPass
                storeFile = file(path)
                storePassword = storePass
            }
        }
    }

    buildTypes {
        release {
            // KÃ½ báº±ng khÃ³a phÃ¡t hÃ nh; chÆ°a Ä‘iá»n key.properties thÃ¬ dá»«ng build (xem bÃªn dÆ°á»›i).
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// KhÃ´ng cho build phÃ¡t hÃ nh khi chÆ°a Ä‘iá»n Ä‘á»§ key.properties (trÃ¡nh kÃ½ nháº§m khÃ³a debug).
tasks.configureEach {
    if (name == "validateSigningRelease" || name == "packageRelease") {
        doFirst {
            val ok = listOf("keyAlias", "storePassword", "keyPassword", "storeFile")
                .all { !keystoreProps.getProperty(it).isNullOrBlank() }
            if (!ok) throw GradleException("ChÆ°a Ä‘iá»n Ä‘á»§ android/key.properties (storePassword, keyPassword).")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
