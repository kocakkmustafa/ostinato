# Ostinato

**Enstrüman pratik koçu — tüm uygun çalgılara açık (ilk motor: çello).**

Kamera+mikrofonla postürünü ve temel tekniğini analiz eder; öğretmenin yanındaymış gibi sesli yönlendirir; öğretmensiz pratik saatlerini ölçülebilir kılar. Marka ve mimari TÜM uygun çalgılara açıktır.

Ortak ilke: on-device pose analizi + deterministik kural motoru — gerçek-zamanlı LLM yok, ham video cihazdan çıkmaz, düşük güvende hüküm yok, her karar açıklanabilir.

- 📋 Ürün planı: [`docs/ostinato-plan.md`](docs/ostinato-plan.md)
- 📐 Aile sözleşmesi (bağlayıcı): [motion-core → docs/00-AILE-MIMARISI.md](https://github.com/kocakkmustafa/motion-core/blob/main/docs/00-AILE-MIMARISI.md)
- 🧩 Ortak çekirdek: [motion-core](https://github.com/kocakkmustafa/motion-core) (pinli sürüm)

> ⚠️ Hazırlık aşaması — üretim kodu, kurucu "Ostinato'a başlayalım" dediğinde V0 kapısıyla açılır.

## Kapılar ve commit kancası

Kancayı kur (bir kez): `bash tool/install_hooks.sh` — commit, CI hızlı kümesinin aynısını (`bash tools/run_gates.sh --set fast`) koşar; MUT-A gecelik/main CI işindedir. Tüm kapılar CI'dadır (`.github/workflows/checks.yml`, `gates-heavy.yml`); kapı ↔ iş tablosu: `python3 tools/check_gate_ci_coverage.py --table`.

_Bu repo YULA AI Holding portföyünün parçasıdır._
