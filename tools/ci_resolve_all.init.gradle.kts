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
                println("ciResolveAll ${project.path}: $name çözülüyor (${configuration.resolve().size} dosya)")
                resolved++
            }
            println("ciResolveAll ${project.path}: $resolved yapılandırma çözüldü, bulunamayan: $missing")
            if (project.path == ":app") {
                check(resolved > 0) { "ciResolveAll :app üzerinde hiçbir yapılandırma çözemedi (AGP adları değişmiş olabilir): $missing" }
            }
        }
    }
}
