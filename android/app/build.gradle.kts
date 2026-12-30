import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Load the Google Maps API key from a non-committed secrets file (or a
// MAPS_API_KEY environment variable in CI). Never hardcode the key in source.
val mapsApiKey: String = run {
    val secretsFile = rootProject.file("secrets.properties")
    val secrets = Properties()
    if (secretsFile.exists()) {
        FileInputStream(secretsFile).use { secrets.load(it) }
    }
    secrets.getProperty("MAPS_API_KEY")
        ?: System.getenv("MAPS_API_KEY")
        ?: ""
}

// Sin clave (o con el texto de ejemplo) la app compila y funciona, pero el mapa
// sale en blanco y nada lo dice hasta abrirlo en un dispositivo. Se avisa aquí;
// no se falla para que los tests y la CI puedan compilar sin clave.
// Se comprueba la forma (las claves de Google son "AIza" + 35 caracteres) y no
// una lista de textos de ejemplo: el caso real fue un PASTE_YOUR_ROTATED_KEY_HERE.
val hasMapsApiKey = Regex("^AIza[0-9A-Za-z_-]{35}$").matches(mapsApiKey.trim())
if (!hasMapsApiKey) {
    logger.error(
        "AVISO: MAPS_API_KEY no tiene forma de clave de Google en " +
            "android/secrets.properties (falta o conserva un texto de ejemplo). " +
            "El mapa de Google saldrá en blanco."
    )
}

// Firma de publicación: android/key.properties (fuera de git) apunta al
// keystore y lleva sus contraseñas. Lo crea tool/crear_keystore.ps1.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) {
        FileInputStream(file).use { load(it) }
    }
}
val releaseKeystoreKeys = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val hasReleaseKeystore = releaseKeystoreKeys.all { !keystoreProperties.getProperty(it).isNullOrBlank() }

android {
    namespace = "com.r3recymed.aparcabicis"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        // AGP 9 lo desactiva por defecto; los flavors aportan @string/app_name
        // mediante resValue.
        resValues = true
    }

    compileOptions {
        // flutter_local_notifications usa APIs de java.time: hacen falta las
        // librerías desugaradas para que funcione en Android antiguos.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.r3recymed.aparcabicis"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Injected into AndroidManifest.xml as ${MAPS_API_KEY}.
        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Sin key.properties, el APK release se firma con la clave de
            // depuración: vale para instalarlo en un móvil de pruebas, no para
            // la tienda. El paquete de publicación (bundle) lo exige: ver abajo.
            signingConfig = signingConfigs.getByName(if (hasReleaseKeystore) "release" else "debug")

            // R8 va activo en release (lo activa Flutter). Las reglas propias
            // conservan lo que flutter_local_notifications lee por reflexión.
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    // Multi-ciudad (RF-0): un flavor por ciudad. Cada ciudad publica un binario
    // con su propio applicationId. El slug de ciudad se pasa además a Dart con
    // `--dart-define=CITY=<slug>` (ver lib/config/app_flavor.dart).
    //   flutter run --flavor demo --dart-define=CITY=demo
    flavorDimensions += "city"
    productFlavors {
        create("demo") {
            dimension = "city"
            applicationIdSuffix = ".demo"
            versionNameSuffix = "-demo"
            resValue("string", "app_name", "Aparcabicis Demo")
        }
        create("palma") {
            dimension = "city"
            applicationIdSuffix = ".palma"
            versionNameSuffix = "-palma"
            resValue("string", "app_name", "Aparcabicis Palma")
        }
    }
}

// Un paquete para Google Play firmado con la clave de depuración no sirve y,
// una vez subido el primero, la clave ya no se puede cambiar sin soporte de
// Google: se corta aquí en vez de descubrirlo al subirlo.
// Se comprueba al planificar las tareas y no al ejecutar la del paquete: así
// falla en segundos, no después de compilarlo todo.
gradle.taskGraph.whenReady {
    val buildsReleaseBundle = allTasks.any {
        it.project == project && it.name.startsWith("bundle") && it.name.endsWith("Release")
    }
    if (buildsReleaseBundle && !hasReleaseKeystore) {
        throw GradleException(
            "Falta android/key.properties (o alguna de sus claves: " +
                releaseKeystoreKeys.joinToString(", ") + "). El paquete de publicación " +
                "no se firma con la clave de depuración. Créalo con tool/crear_keystore.ps1."
        )
    }
    // En un APK de prueba el mapa en blanco es un aviso; en el paquete que va a
    // la tienda, un fallo.
    if (buildsReleaseBundle && !hasMapsApiKey) {
        throw GradleException(
            "MAPS_API_KEY no tiene forma de clave de Google en android/secrets.properties: " +
                "el paquete de publicación saldría con el mapa en blanco."
        )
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
    // Requerido por flutter_local_notifications (core library desugaring).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
