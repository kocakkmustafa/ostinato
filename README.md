# Ostinato

**Enstrüman pratik uygulaması — mağazadaki adı "Ostinato: Music Practice"; ilk kurs gitar, marka ve mimari tüm uygun çalgılara açık.**

Satıştaki uygulama (kaynak: `docs/store/listing.json` ve `assets/content/guitar_journey.v1.json`): 10 modülde 60 özgün gitar dersi; her derste açıklama, uygulama görevi, öz denetim ve kolay seçenekler; kurs anlatımı 14 dilde. Ek başlangıç kursları piyano, ukulele, bas ve şan için yazılı çalışma sunar; bu kurslarda canlı nota, parmak tekniği ve ses doğruluğu geri bildirimi yoktur. İsteğe bağlı mikrofon pratiği, kullanıcı izniyle cihaz üstünde yaklaşık tek nota gözlemi gösterir; nota doğruluğu ya da ustalık puanı vermez, ham ses yüklenmez. Kamera duruş puanı sunulmaz; bu sürümde gösterim videosu yoktur. Ders sayıları ve içerik ders dosyalarındadır (`assets/content/`).

Mimari ilke (kamera yüzeyleri şu an kapalıdır; bayraklar `lib/app/ostinato_release_policy.dart`): on-device pose analizi + deterministik kural motoru — gerçek-zamanlı LLM yok, ham video cihazdan çıkmaz, düşük güvende hüküm yok, her karar açıklanabilir.

- 📋 Ürün planı: [`docs/ostinato-plan.md`](docs/ostinato-plan.md)
- 📐 Aile sözleşmesi (bağlayıcı): [motion-core → docs/00-AILE-MIMARISI.md](https://github.com/kocakkmustafa/motion-core/blob/main/docs/00-AILE-MIMARISI.md)
- 🧩 Ortak çekirdek: [motion-core](https://github.com/kocakkmustafa/motion-core) (pinli sürüm)

> Durum: geliştirme sürüyor. Değişiklikler görev emriyle girer ve aşağıdaki kapılardan geçer.

## Kapılar ve commit kancası

Kancayı kur (bir kez): `bash tool/install_hooks.sh` — commit, CI hızlı kümesinin aynısını (`bash tools/run_gates.sh --set fast`) koşar; MUT-A gecelik/main CI işindedir. Tüm kapılar CI'dadır (`.github/workflows/checks.yml`, `gates-heavy.yml`); kapı ↔ iş tablosu: `python3 tools/check_gate_ci_coverage.py --table`.

_Bu repo YULA AI Holding portföyünün parçasıdır._
