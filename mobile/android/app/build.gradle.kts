import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// A chave de assinatura da loja NUNCA entra no repositório: ela mora em
// `android/key.properties` (ignorado pelo git) e aponta para o arquivo `.jks`.
// O modelo está em `key.properties.example`; o passo a passo, em
// `docs/lojas/README.md`.
val chaveDeAssinatura = Properties().apply {
    val arquivo = rootProject.file("key.properties")
    if (arquivo.exists()) FileInputStream(arquivo).use { load(it) }
}
val temChaveDeLoja = chaveDeAssinatura.isNotEmpty()

android {
    namespace = "br.com.rotaverde.rota_verde"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // O identificador do aplicativo NÃO muda depois da primeira publicação:
        // é ele que identifica o app na Google Play. Ver `docs/lojas/README.md`.
        applicationId = "br.com.rotaverde.rota_verde"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("loja") {
            if (temChaveDeLoja) {
                keyAlias = chaveDeAssinatura.getProperty("keyAlias")
                keyPassword = chaveDeAssinatura.getProperty("keyPassword")
                storeFile = file(chaveDeAssinatura.getProperty("storeFile"))
                storePassword = chaveDeAssinatura.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Com `key.properties`, o pacote sai assinado com a chave da loja.
            // Sem ele, assina com a chave de depuração só para o
            // `flutter run --release` e o `flutter build` continuarem
            // funcionando; um pacote assim é RECUSADO pela Google Play.
            signingConfig = if (temChaveDeLoja) {
                signingConfigs.getByName("loja")
            } else {
                logger.warn(
                    "AVISO: android/key.properties não existe; o pacote de " +
                        "release está sendo assinado com a chave de depuração " +
                        "e NÃO serve para a loja.",
                )
                signingConfigs.getByName("debug")
            }
            // Encolhe e ofusca o código Java/Kotlin (o Dart já é compilado) e
            // tira os recursos sem uso: o pacote fica menor.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
