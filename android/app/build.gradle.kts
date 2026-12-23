@file:Suppress("DEPRECATION")

import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ⑤a — İMZA YAPILANDIRMASI (O-103, yayın engeli denetimi kalemi 5).
//
// ÖLÇÜLDÜ (2026-08-12, artefakttan): bu blok şablonun TODO'suyla duruyordu ve
// `assembleRelease` gerçekten koştuğunda üretilen APK'nın imzası
// `C=US, O=Android, CN=Android Debug` çıkıyordu — yani release yapısı
// SESSİZCE debug anahtarıyla imzalanıyordu. Mağaza böyle bir paketi reddeder;
// daha kötüsü, kusur bir hata mesajı üretmiyor.
//
// ⚠️ GÜNCELLEME (motion-core consumer-matrix taraması, 2026-08-19): bu blok
// "geri-düşme KALDIRILAMAZ — kaldırılırsa debug yapıları bile yapılandırma
// anında patlar" diyordu, ama bu ÖLÇÜLMEMİŞ bir varsayımdı (LifeOS'un kendi
// deseninden miras). jablab aynı sınıf kusuru `J-215`'te SERT DURMAYA çevirdi
// ve KENDİ `--dry-run` ölçümüyle kanıtladı: `signingConfig = null` release'in
// debug yapılarını KIRMIYOR (yalnız release görev grafiği etkileniyor). Desen
// artık buraya da taşındı: geri-düşme YOK, kapı SESSİZ değil.
//
// `verifyReleaseSigning` GÖREV ADI ve `assembleRelease`/`bundleRelease`e
// BAĞLANTISI BİLEREK KORUNDU (jablab'ın `taskGraph.whenReady` desenine tam
// geçilmedi): `tools/validate_release_signing.py` bu ikisini METİN
// düzeyinde arıyor — bu deponun her-commit süiti Gradle koşturmuyor, o
// yüzden görevin VARLIĞI ve BAĞLANTISI (kaydın kendisi değil, adı+teli) tek
// kanıt kanalı. Değişen yalnız görevin gövdesi: `logger.error` (log basıp
// devam) yerine `GradleException` (durur).
//
// SINIR: keystore'un KENDİSİ kurucudadır (sır). Bu blok onu beklemez —
// hat-yereli iş, kurucu kaleminin altına saklanmadan bugün kapanır.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

// CI KAÇIŞ KAPISI — ailenin `allowDebugSigning` deseni (köken: Gravita
// G-192, Lissom'un bayrağıyla birleştirdi; jablab JAB-P0-004'te + choreia
// CHO-P0-002'de aynı desen; ostinato beşin son eksiğiydi — motion-core
// consumer-matrix'inin `android_release` adımı HER app'te aynı komutu
// (`flutter build apk --release -PallowDebugSigning=true`) koşuyor, bu
// bayrak olmadan bu adım SESSİZCE değil AÇIKÇA da geçemezdi, çünkü CI'da
// gerçek keystore YOK ve OLMAMALI (sır, kurucuda). Bayrak bilerek AÇIK bir
// karar gerektirir; sessiz varsayılan DEĞİŞMEDİ (bayraksız hâlâ throw).
val allowDebugSigning: Boolean =
    (project.findProperty("allowDebugSigning") as String?) == "true"

// OST-288: android-all jar'ını Gradle önbelleğinden sabit bir dizine kopyalar (Robolectric'in beklediği dosya adıyla).
val robolectricAndroidAll by configurations.creating {
    isCanBeConsumed = false
    isCanBeResolved = true
}
val robolectricDir = layout.buildDirectory.dir("robolectric-deps")
tasks.register<Copy>("prepareRobolectricAndroidAll") {
    from(robolectricAndroidAll)
    into(robolectricDir)
}

android {
    namespace = "com.yulalab.ostinato"
    compileSdk = 37
    buildToolsVersion = "37.0.0"
    ndkVersion = "30.0.16248370"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.yulalab.ostinato"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Yalnız gerçek anahtar VARSA tanımlanır. Boş/yer-tutucu bir release
        // config tanımlamak, olmayan bir imzayı VARMIŞ gibi gösterirdi.
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
                storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String?
            }
        }
    }

    buildTypes {
        release {
            isDebuggable = false
            isJniDebuggable = false
            // Üç hâl, `if`in kendi zincirinde AÇIKÇA ayrılmış (`tools/
            // validate_release_signing.py`nin CONDITIONAL kontrolü
            // `signingConfig = if (` metnini arıyor — `when` bunu kaçırırdı):
            //   1) gerçek anahtar VAR → onunla imzala (üretim yolu).
            //   2) anahtar YOK ama `-PallowDebugSigning=true` AÇIKÇA verildi
            //      → debug anahtarıyla imzala (yalnız CI/yerel kod-yolu
            //      kanıtı; `verifyReleaseSigning` bunu GÜRÜLTÜLÜ uyarır,
            //      Play'e yüklenebilir bir artefakt DEĞİLDİR).
            //   3) ikisi de yok → `null`, `verifyReleaseSigning` GradleException
            //      ile durur (O-103 → J-215 sertliği, DEĞİŞMEDİ).
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else if (allowDebugSigning) {
                signingConfigs.getByName("debug")
            } else {
                null
            }
        }
    }
    // Robolectric 4.17 on JDK 25 needs this export in the unit-test worker.
    testOptions {
        unitTests {
            all {
                it.jvmArgs("--add-exports=java.base/jdk.internal.access=ALL-UNNAMED")
                // OST-288: Robolectric `android-all` jar'ı test anında Maven'dan indirilmesin; Gradle bağımlılığı
                // olarak çözülür (~/.gradle önbelleği + ciResolveAll ön-çözmesi) ve çevrimdışı modda okunur.
                it.dependsOn("prepareRobolectricAndroidAll")
                it.systemProperty("robolectric.offline", "true")
                it.systemProperty("robolectric.dependency.dir", robolectricDir.get().asFile.absolutePath)
            }
        }
    }
}

// O2-063 (OST-019): the CAMERA permission follows the camera-lesson flag.
// The flag `ostinatoCameraLessonsOpen` in lib/app/ostinato_release_policy.dart
// is read here, so the permission and the feature can never drift apart:
//   false (today) → main manifest only; its `tools:node="remove"` keeps the
//                   plugins' CAMERA out of every build (release checked in CI
//                   by tools/verify_merged_manifest_no_camera.py);
//   true          → src/cameraLessons/AndroidManifest.xml is the debug,
//                   profile and release overlay and declares CAMERA, with
//                   both camera features optional.
// A device trial with the permission = set the flag to true locally and
// build; nothing else to change. If the line cannot be read the build stops.
val cameraLessonsOpen: Boolean = run {
    val policy = rootProject.file("../lib/app/ostinato_release_policy.dart")
    // Anchored to the line start: a commented-out copy never counts.
    val m = Regex("""(?m)^const bool ostinatoCameraLessonsOpen = (true|false);""")
        .findAll(policy.readText()).toList()
    if (m.size != 1) {
        throw GradleException(
            "O2-063: expected one ostinatoCameraLessonsOpen line in $policy, " +
                "found ${m.size}"
        )
    }
    m.single().groupValues[1] == "true"
}
if (cameraLessonsOpen) {
    listOf("debug", "profile", "release").forEach { name ->
        android.sourceSets.maybeCreate(name)
            .manifest.srcFile("src/cameraLessons/AndroidManifest.xml")
    }
    logger.lifecycle("O2-063: camera lessons flag ON, CAMERA permission declared")
}

// O2-162: the Bluetooth permissions follow `ostinatoMidiBluetoothAvailable` in
// the same way. While it is false nothing is merged. The file is added, not put
// in the place of a build type's manifest, so it also fits beside the overlay
// above. If the line cannot be read the build stops.
androidComponents {
    val policy = rootProject.file("../lib/app/ostinato_release_policy.dart")
    val flags = Regex("(?m)^const bool ostinatoMidiBluetoothAvailable = (true|false);")
        .findAll(policy.readText()).toList()
    if (flags.size != 1) {
        throw GradleException(
            "O2-162: expected one ostinatoMidiBluetoothAvailable line in $policy, " +
                "found ${flags.size}"
        )
    }
    if (flags.single().groupValues[1] == "true") {
        onVariants { variant ->
            variant.sources.manifests.addStaticManifestFile("src/bluetoothMidi/AndroidManifest.xml")
        }
        logger.lifecycle("O2-162: Bluetooth keyboard flag ON, its permissions declared")
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// ⑤a KAPISI — sessiz düşmeyi ADIYLA söyleyen görev (O-103 → J-215 sertliği).
//
// Neden bir görev, neden yapılandırma-anı `throw` değil: yapılandırma anında
// fırlatmak `--debug` yapılarını da kırardı. Bu görev YALNIZ release
// paketleme yolunda çalışır ve o yolda kusur ADIYLA görünür.
//
// ⛔ Kapı, keystore'un VARLIĞINI şart koşmaz (o kurucuda) — SESSİZLİĞİ
// yasaklar. Kurucu keystore'u verdiği an kapı kendiliğinden susar.
val verifyReleaseSigning = tasks.register("verifyReleaseSigning") {
    doLast {
        // ⚠️ İKİ YÖNDE ölçülür (test/android_signing_test.dart'ta adıyla
        // korunuyor): bayrak VERİLMEDİĞİNDE hâlâ DURMALI (aşağıda), VERİLDİĞİNDE
        // ise SUSUP yalnız uyarı basmalı — bir kapı kendi kaçış bayrağını
        // ENGELLERSE o bayrak hiç var olmamış demektir.
        if (hasReleaseKeystore) {
            logger.lifecycle("✅ RELEASE İMZASI: key.properties bulundu, " +
                "release yapılandırması kullanılıyor.")
        } else if (allowDebugSigning) {
            logger.warn(
                "\n⚠️  RELEASE DEBUG ANAHTARIYLA İMZALANIYOR " +
                "(-PallowDebugSigning=true). Bu artefakt yalnız RELEASE KOD " +
                "YOLUNUN derlendiğini kanıtlar — Play'e YÜKLENEMEZ, yerel/CI " +
                "denemesi içindir.\n"
            )
        } else {
            throw GradleException(
                "\n⛔ RELEASE İMZASI: `android/key.properties` YOK → bu paket " +
                "imzasız kalır (signingConfig artık null — debug'a DÜŞMÜYOR).\n" +
                "   Mağaza imzasız/yanlış-imzalı bir paketi REDDEDER. Ölçüldü " +
                "2026-08-12: önceki (debug'a düşen) sürümün ürettiği APK'nın " +
                "imzası gerçekten `CN=Android Debug` çıkmıştı.\n" +
                "   Bu bir yapılandırma kusuru DEĞİL: yapılandırma hazır, " +
                "eksik olan KEYSTORE (kurucu kalemi, ~/.secrets/yula/).\n" +
                "   Gerekli: keyAlias · keyPassword · storeFile · storePassword\n" +
                "   Yalnız RELEASE KOD YOLUNUN derlendiğini (imzalı yayın " +
                "DEĞİL) kanıtlamak için: " +
                "./gradlew :app:assembleRelease -PallowDebugSigning=true\n"
            )
        }
    }
}

tasks.matching { it.name == "assembleRelease" || it.name == "bundleRelease" }
    .configureEach { dependsOn(verifyReleaseSigning) }

flutter {
    source = "../.."
}

dependencies {
    // OST-186 (karar H-21): two transitive Android components are lifted to
    // their patched versions by a version CONSTRAINT (it only raises the
    // resolved version of a component some dependency already brings in; it
    // adds no dependency of its own and does not touch the pinned MediaPipe
    // `tasks-vision` 0.10.29, whose POM asks for protobuf-javalite 4.26.1 as a
    // plain version, not `strictly`).
    constraints {
        implementation("com.google.guava:guava:33.7.2-android") {
            because("GHSA-xxph-c9ww-hj94 (CVE-2026-102554) is fixed in 33.7.2")
        }
        implementation("com.google.protobuf:protobuf-javalite:4.27.5") {
            because("GHSA-735f-pc8j-v9w8 (CVE-2024-7254) is fixed in 4.27.5")
        }
    }
    // Pure JVM capture-state fakes; no Android microphone or device required.
    testImplementation("junit:junit:4.13.2")
    // The channel/vendor integration tests exercise the real plugin on a JVM looper.
    testImplementation("org.mockito:mockito-core:5.23.0")
    testImplementation("org.robolectric:robolectric:4.17")
    // OST-288: testler @Config'siz ve manifestsiz koşar; Robolectric 4.17 SDK 23'ü seçer (CI + yerel ölçüm 2026-12-11:
    // "android-all-instrumented-6.0.1_r3-robolectric-r1-i7.jar"). Robolectric ya da SDK seçimi değişirse bu sürüm de değişir;
    // hata "Unable to locate dependency" ise istenen dosya adı günlükte yazar.
    "robolectricAndroidAll"("org.robolectric:android-all-instrumented:6.0.1_r3-robolectric-r1-i7")
}
