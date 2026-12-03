# İçerik manifesti: amaç, kapsam ve bilinen risk (OST-087, DEN-GV-17)

## Amaç: BOZULMA TESPİTİ
`assets/motion_content/manifest.json`, pakete giren yazılı içeriğin her dosyası için uzunluk ve SHA-256 taşır.
Kanonik kayıt `tool/build_guitar_integrity_manifest.dart` ile üretilir; CI ve yerel kapı `--check` ile
dosyaların kayıtla aynı olduğunu doğrular. Yakaladığı şey: **kazara bozulma ve kayıtsız değişiklik**
(yarım yazılmış, yanlış birleştirilmiş, elle düzenlenmiş dosya).

## Kapsam: paketlenen = manifestli
| Üye | Kaynak |
|---|---|
| 5 kurs JSON'u (`assets/content/*.v1.json`) | gözden geçirilmiş sabit liste (`courseIntegrityAssets`) |
| `content/v1/gtr/` (doğrudan dosyalar) | `packagedContentDirectories` |
| `content/v1/ear/` (doğrudan dosyalar) | `packagedContentDirectories` |

- `content/v1/pno/` ve `content/v1/voc/` pakete GİRMEZ (`pubspec.yaml` listelemez), bu yüzden manifestte yoktur.
  Pakete girerlerse `pubspec.yaml`a eklenir VE `packagedContentDirectories`e eklenir; biri eksikse kapı kırmızıdır.
- Flutter'ın dizin girdisi yalnız doğrudan dosyaları paketler; üretici de aynı şekilde yalnız doğrudan dosyaları sayar.
- İki yönlü denetim (`--check`, `pubspecContentProblems`): `pubspec.yaml`daki her `content/v1/…/` girdisi üye listesinde
  ve diskte olmalı; üye listesindeki her dizin `pubspec.yaml`da olmalı. Aksi KIRMIZI (sessiz yeşil yok).

## Bilinen risk (kabul edilen sınır)
- Manifest **imzasızdır ve aynı pakette durur.** Paketi değiştirebilen biri manifesti de yeniden üretebilir. Bu bir
  kimlik/bütünlük kanıtı DEĞİL, bozulma tespitidir.
- **Kilit yalnız istemcidedir.** Ücretli içerik uygulama paketinde şifresiz durur; paketi açan biri `gtr/` ve `ear/`
  içeriğini (ücretli aşamalar dahil) okuyabilir ve istemci tarafındaki kilidi (`course_access.dart`,
  `ostinato_paid_access.dart`) atlatabilir. Manifest bunu ENGELLEMEZ.
- Karar (2026-12-01, B3-2 / DEN-KT-23): ücretli içeriğin pakette şifresiz olması **2.0'da bilinen sınır olarak kabul
  edildi.** Sunucudan teslim 2.x adayıdır; paket içi şifreleme çevrimdışı-önce mimari ve 7 gün kuralıyla çelişir.
  Ürün riski olarak kayıtlıdır; kabul kararı Yönetim/Orchestration'ındır.

## İçerik değişince manifest nasıl tazelenir
1. `main`i dala birleştir (elle birleştirme yok; `manifest.json` çakışırsa çözüm: `main`i al, aşağıdaki komutla yeniden üret).
2. Uygulama kökünde: `dart run tool/build_guitar_integrity_manifest.dart --write`
3. Doğrula: `dart run tool/build_guitar_integrity_manifest.dart --check` ve `flutter test test/content_packaging_manifest_test.dart`.
4. `manifest.json`ı elle düzenleme; çıktı kanonik bayttır.
