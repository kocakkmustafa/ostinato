# Ostinato

**Enstrüman pratik uygulaması — mağazadaki adı "Ostinato: Music Practice"; ilk kurs gitar, marka ve mimari tüm uygun çalgılara açık.**

Uygulama (kaynak: `docs/store/listing.json`, `content/v1/` ve `assets/content/guitar_journey.v1.json`): gitar, kulak eğitimi, ses (vokal) ve piyano olmak üzere dört kursta 731 ders ve 14 seviye testi; kütüphanede ayrıca kurs ders sayısına katılmayan 10 duruş dersi. Sayım tek tanımdır (H-19): ders = kurs kataloğu dersi, seviye testleri ayrı, tek toplam yazılmaz; `python3 tool/count_lessons.py` ve `test/lesson_counts_test.dart` ölçer. Gitar yolculuğu ("Yolum", `guitar_journey.v1.json`) 10 modülde 60 adımdır; adımlar ders sayılmaz. Her derste açıklama, uygulama görevi, öz denetim ve kolay seçenekler; kurs anlatımı 14 dilde. Kulak eğitiminde alıştırmalar ekranda çalışır ve cevapları kontrol eder, alkış dersleri alkışı dinler; kulak eğitimindeki söyleme bölümleri ölçülmez. Ses kursunda uygulama söylenen notaların yalnız bir kısmını ölçer, kalanını kişi kendisi işaretler; söyleme ve mırıldanma görevleri 18 yaş ve üzeri içindir. Piyano kursunda tuşlar kablolu ya da Bluetooth bir klavyeden okunur; klavye yoksa mikrofon yalnız tek tek çalınan notaları değerlendirir. Gerçek piyano, klavye ve telefonla deneme henüz yapılmadı. Başka çalgı kursları (ukulele, bas) bu sürümde açık değildir ve pakete girmez; ukulele ve bas yazılı içerik dosyaları depodan kaldırıldı (OST-134). İsteğe bağlı mikrofon pratiği, kullanıcı izniyle cihaz üstünde yaklaşık tek nota gözlemi gösterir; nota doğruluğu ya da ustalık puanı vermez, ham ses yüklenmez. Kamera duruş puanı sunulmaz; bu sürümde gösterim videosu yoktur. Ders içeriği ders dosyalarındadır (`content/v1/`, `assets/content/`).

Mimari ilke (yedi gitar dersinde isteğe bağlı kamera; kapalı yüzeylerin bayrakları `lib/app/ostinato_release_policy.dart`): on-device pose analizi + deterministik kural motoru — gerçek-zamanlı LLM yok, kamera görüntüsü cihazda işlenir, düşük güvende hüküm yok, her karar açıklanabilir.

- 📋 Ürün planı: [`docs/ostinato-plan.md`](docs/ostinato-plan.md)
- 📐 Aile sözleşmesi (bağlayıcı): [motion-core → docs/00-AILE-MIMARISI.md](https://github.com/kocakkmustafa/motion-core/blob/main/docs/00-AILE-MIMARISI.md)
- 🧩 Ortak çekirdek: [motion-core](https://github.com/kocakkmustafa/motion-core) (pinli sürüm)
- 🛠️ Operasyon belgeleri (olay el kitabı, işletme rehberi, kademeli yayın planı, yapılandırma envanteri): [`docs/operations/README.md`](docs/operations/README.md)
- 📖 El kitabı (mimari, sıfırdan kurulum, kararlar, devir): [`docs/handbook/README.md`](docs/handbook/README.md)

> Durum: geliştirme sürüyor. Değişiklikler görev emriyle girer ve aşağıdaki kapılardan geçer.

## Kapılar ve commit kancası

Kancayı kur (bir kez): `bash tool/install_hooks.sh` — commit, CI hızlı kümesinin aynısını (`bash tools/run_gates.sh --set fast`) koşar; MUT-A gecelik/main CI işindedir. Tüm kapılar CI'dadır (`.github/workflows/checks.yml`, `gates-heavy.yml`); kapı ↔ iş tablosu: `python3 tools/check_gate_ci_coverage.py --table`.

_Bu repo Yula Lab portföyünün parçasıdır._
