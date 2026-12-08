import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// PGX-408: chave de envio (Play App Signing). Os valores vêm de android/key.properties (fora do
// git) ou das variáveis CC_UPLOAD_* (CI, a partir do Infisical do Gava). Nada de segredo no código.
val chaveEnvio = Properties().apply {
    val arquivo = rootProject.file("key.properties")
    if (arquivo.exists()) FileInputStream(arquivo).use { load(it) }
}
fun valorChave(propriedade: String, variavel: String): String? =
    chaveEnvio.getProperty(propriedade) ?: System.getenv(variavel)
val arquivoChave = valorChave("storeFile", "CC_UPLOAD_STORE_FILE")
val temChaveEnvio = arquivoChave != null && file(arquivoChave).exists()

android {
    namespace = "app.cotacerta"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.cotacerta"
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
            if (temChaveEnvio) {
                storeFile = file(arquivoChave!!)
                storePassword = valorChave("storePassword", "CC_UPLOAD_STORE_PASSWORD")
                keyAlias = valorChave("keyAlias", "CC_UPLOAD_KEY_ALIAS")
                keyPassword = valorChave("keyPassword", "CC_UPLOAD_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (temChaveEnvio) {
                signingConfigs.getByName("release")
            } else {
                // Sem a chave (dev local, CI de debug): assina com a de debug, que a Play recusa.
                logger.warn("Cota Certa: sem chave de envio; release assinado com a chave de debug.")
                signingConfigs.getByName("debug")
            }
        }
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
