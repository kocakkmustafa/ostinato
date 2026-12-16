// OST-267 — CI "bağımlılıkları ön-çöz" görevi. YALNIZ çözer/indirir: derleme, test, lint YOK.
//
//   android/gradlew -p android -I tools/ci_resolve_all.init.gradle.kts ciResolveAll
//
// Neden ayrı adım: paket sunucusunun 429/5xx'i derleme ve test adımlarını rastgele kırıyordu (#278, #283).
// Yeniden deneme YALNIZ bu salt çözme adımındadır (tools/ci_net_retry.py); appbundle ve JVM test adımları TEK kez koşar,
// bu yüzden yeniden deneme test/derleme kırmızısını yeşile çeviremez. İndirilenler ~/.gradle önbelleğine yazılır;
// sonraki adımlar sıcak önbellekten okur.
//
// Çözülenler: her projede debug/release derleme + çalışma classpath'i ve debug birim testi classpath'i
// (#283 testin classpath'inde düştü). Hata yutulmaz: çözülemeyen bir kalem görevi (ve adımı) KIRMIZI yapar.
// KAPSAM SINIRI: AGP'nin görev içinde oluşturduğu geçici yapılandırmalar (aapt2, R8, lint vb.) adla sayılamaz;
// onları ilk başarılı derleme önbelleğe yazar.
//
// Not (yerel koşu 2026-12-04): düz `configuration.resolve()` Android'de "variant ambiguity" ile düşer (artifactType
// istenmediği için); AGP'nin kendi yaptığı gibi `artifactType=android-classes-jar` görünümüyle çözülür. Yalnız dış modüller
// (proje bağımlılıkları değil: onların çıktısı derlemeden gelir, ön-çözmede olmaz).
import org.gradle.api.artifacts.component.ModuleComponentIdentifier
import org.gradle.api.attributes.Attribute

allprojects {
    tasks.register("ciResolveAll") {
        group = "ci"
        description = "Derleme ve test classpath bağımlılıklarını çözer ve indirir (derleme/test koşmaz)."
        doLast {
            val wanted = listOf(
                "debugCompileClasspath",
                "debugRuntimeClasspath",
                "releaseCompileClasspath",
                "releaseRuntimeClasspath",
                "debugUnitTestCompileClasspath",
                "debugUnitTestRuntimeClasspath",
            )
            var resolved = 0
            val missing = mutableListOf<String>()
            for (name in wanted) {
                val configuration = project.configurations.findByName(name)
                if (configuration == null || !configuration.isCanBeResolved) {
                    missing.add(name)
                    continue
                }
                val view = configuration.incoming.artifactView {
                    attributes { attribute(Attribute.of("artifactType", String::class.java), "android-classes-jar") }
                    componentFilter { it is ModuleComponentIdentifier }
                }
                println("ciResolveAll ${project.path}: $name çözülüyor (${view.files.files.size} dosya)")
                resolved++
            }
            // OST-288: Robolectric android-all jar'ı (düz jar; artifactType görünümü gerekmez). :app dışında yoktur.
            project.configurations.findByName("robolectricAndroidAll")?.let {
                println("ciResolveAll ${project.path}: robolectricAndroidAll çözülüyor (${it.resolve().size} dosya)")
                resolved++
            }
            println("ciResolveAll ${project.path}: $resolved yapılandırma çözüldü, bulunamayan: $missing")
            if (project.path == ":app") {
                // Altısı da zorunlu: bir ad AGP'de değişirse sessizce eksik kalmasın (#283 testin classpath'inde düştü).
                check(missing.isEmpty()) { "ciResolveAll :app üzerinde çözülemeyen/bulunamayan yapılandırma (AGP adları değişmiş olabilir): $missing" }
            }
        }
    }
}
