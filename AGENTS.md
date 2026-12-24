# YULAlab — yerel Codex girişi

Önce [ortak bağlam girişini](../../../AGENTS.md), ardından [bu reponun tek yerel ürün/güvenlik kaynağını](CLAUDE.md) oku. CLAUDE.md içindeki yerel bilgiler Codex ve Claude için aynıdır; teknik yöntemi model seçer, dosya işlem yetkisi üretmez.

Bu bölümler Codex ve diğer kod ajanları içindir; kısa tutulur. Çelişkide CLAUDE.md doğrudur.

## Yığın
- Flutter (stable) / Dart `^3.11.0`; Supabase istemcisi (`supabase_flutter`). Durum yönetimi: yok; `ChangeNotifier`/`ValueNotifier`.
- Alt paketler: `packages/ostinato_audio`, `packages/ostinato_posture`. Ortak altyapı Motion Core'dan (git pini) gelir.
- Kurulum: `flutter pub get` · Analiz: `flutter analyze` · Test: `flutter test`
- Alt paket testleri: `(cd packages/ostinato_audio && flutter test)` ve `(cd packages/ostinato_posture && flutter test)`.
- CI'daki doğrulayıcılar (`.github/workflows/checks.yml`): `python3 tool/build_message_ids.py --check`, `python3 tool/curriculum_lint.py --check`, `python3 tools/validate_privacy_manifest.py`, `python3 tools/validate_surface_honesty.py`.

## Kurallar
- **Minimal diff:** yalnız istenen dosyalara dokun; biçimlendirme ya da yeniden adlandırma turu yapma.
- Yerelleştirme: metinler `assets/l10n/<dil>.json` (14 katalog); anahtar, EN+TR kaynak çiftinin message id'sidir. Yeni UI metnini id'ye bağla, 14 kataloğa çevirisiyle ekle; ardından `python3 tool/build_message_ids.py --check` geçmeli. Tek yerelleştirme mekanizması bu JSON katalogları ve message id tablosudur.
- Metin eklenince ya da çıkınca: `python3 tool/build_message_ids.py --pin` (`tool/message_id_inventory.txt` yazılır, gelen ve giden metinler basılır; oku, sonra commit et).
- Dal birleştirirken çakışan üretilmiş dosyalar elle çözülmez. `lib/app/app_message_ids.dart` ve `assets/l10n/`: birleştirme açıkken `python3 tool/build_message_ids.py --join` iki tarafın metinlerini alır (tek tarafı alıp `--add` koşmak Dart'taki metinleri kaybeder). Bir tarafın sildiği metinleri basar: öbür taraf birini yeni kullanıyorsa geri ekle. İki tarafın ayrı değiştirdiği metinleri de listeler: adı geçen her dosyada karar ver, `--join`i bir daha koşma. Öbür dosyalar çözülünce sırayla `python3 tool/split_l10n_courses.py`, `--pin`, `--check`. Köprü (`lib/src/rust/`, `rust/src/frb_generated.rs`, `rust/probe/src/frb_generated.rs`, `test/support/rust_probe/`): önce elle yazılan Rust dosyaları birleştirilir, köprü dosyaları iki taraftan herhangi birinden alınır ve `rust/README.md`deki iki komutla (uygulama ve test köprüsü) yeniden üretilir.
- Testler: uygulama testleri `test/*_test.dart`, alt paketlerde `packages/*/test/`, betik testleri `tool/test_*.py` ve `tools/test_*.py`. Yeni davranışa test ekle; mevcut testi silme ya da atlatma.
- Kullanıcıya "yanlış/wrong" gösterilmez. Düşük güvende hüküm verilmez; tıbbi iddia yoktur; ham video cihazda kalır (CLAUDE.md).
- Bitirmeden: analiz ve test temiz olmalı; çıktının son 5 satırını rapora koy.
- Yerel kapılar: `bash tool/install_hooks.sh` commit kancasını kurar (`tools/run_gates.sh --set fast` = CI hızlı kümesi); atlanmaz, `--no-verify`, force push ve bypass yok. Kapı gevşetme (eşik düşürme, `continue-on-error`, `|| true`, `if: false`) yasak; `tools/check_gate_ci_coverage.py` bunu CI'da denetler.

## Dokunulmaz
- Sır dosyaları (`.env*`, anahtarlar, `~/.secrets`) açılmaz, yazılmaz; sır işi kurucudadır.
- İmzalama yapılandırması, fiyat/abonelik kimlikleri, Supabase göçleri ve şeması — yalnız görev emriyle. Fiyat/abonelik değişikliği ve canlı veride geri alınamaz silme kurucu sözü ister.
- Mağaza meta verisi ve sürüm numarası (`pubspec.yaml` `version`) — yalnız görev emriyle. Mağazaya yazma ve 2.0'ın halka açılması kurucu sözü ister.
- Motion Core pini (`pubspec.yaml` ve alt paketlerdeki git `ref`) — yalnız görev emriyle; pin güncellemesinde Core PR'ı normal merge commit ile alınır (squash yasak).
- Sürüm bayrakları (`lib/app/ostinato_release_policy.dart`) görev emri olmadan değişmez. Kamera bayrağı kalmadı: yedi gitar dersinin isteğe bağlı kamera bölümü olağan davranıştır (O2-078).
- Kayıtlı ders içeriği ve ders sırası (`content/`) — yalnız görev emriyle.
- Burun Farkı ve Iron Bank projelerine dokunulmaz.
