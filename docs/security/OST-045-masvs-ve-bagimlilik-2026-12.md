# Güvenlik denetimi özeti — OWASP MASVS ve bağımlılık taraması (2026-12-03, yenilendi 2026-12-16)

Bu belge kamuya açık bir özettir. Ayrıntılı bulgular özel kayıtta tutulur; güvenlik bildirimi için [SECURITY.md](../../SECURITY.md) (GitHub özel güvenlik bildirimi) kullanılır. Uygulamanın dışa açık yüzeyinin dökümü: [ATTACK-SURFACE.md](ATTACK-SURFACE.md) (İngilizce).

**2026-12-16 refresh at `aec50ee2`.** Bu yenilemede değişenler:
- Bağımlılık açıkları bölümü güncellendi: iki süreli muafiyet OST-186 ile kaldırıldı (`osv-scanner.toml:13-17`); "gerekçeli süreli istisna" cümlesi kaldırıldı.
- Tarama kurulumu bölümü eklendi (osv-scanner ve gitleaks işleri, tek gitleaks muafiyeti, `tools/check_workflow_hardening.py` bekçisi).
- Oturum depolaması eklendi (iOS Keychain, Android Keystore, yedek dışı bırakma, çökme yolunun kapalı olduğu, kamera ve mikrofon ifadeleri) ve her "geçti" hükmüne kanıt işaretçisi konuldu.
- Birleşik Android manifestinin CI'da denetlendiği (`.github/workflows/checks.yml:320`) yazıldı; eski "birleşik manifest doğrulanmadı" ifadesi bu ölçüde güncellendi.
- Kanıt işaretçisi bulunamayan hükümler "doğrulanmadı" olarak işaretlendi (aşağıda).
- 24 kontrolün sayımı (3 / 2 / 19) bu yenilemede yeniden hesaplanmadı: "doğrulanmadı".

**2026-12-24 recount at `16fee464`** (O2-116, conditions B18 and B19; core at the pin in `pubspec.lock`, server functions at core `f26c2397`, the newest one on this computer). One AI session of ours read all 24 controls again in the source; no outside person took part, and no device, live server, signed package or store panel was read. Where this section and an older one differ, this one holds.

| State | 2026-12-03 | 2026-12-24 |
|---|---|---|
| Passed, in the source | 3 | 7 |
| Not applicable | 2 | 2 |
| Failed | 19 | 14 |
| Cannot be decided from the source | 0 | 1 |

None of the 14 is graded critical or high. The details are in the private record; to report a problem see [SECURITY.md](../../SECURITY.md).

**iOS pods, read by hand on 2026-12-24.** The scanner has no reader for `Podfile.lock`. A comment in `security.yml` says that pods are read through the SBOM; whether that finds anything for them was not verified. So the eight published plugin packages behind the pods and MediaPipe (`MediaPipeTasksVision`, `MediaPipeTasksCommon` 0.10.21) were asked for by name at osv.dev (Pub, PyPI, npm, Maven, SwiftURL) and in the GitHub advisory list (Pub and Swift). Nothing was found under these names. Three limits: these lists hold little about Pub and nothing about CocoaPods; the two pods from our own core are in no such list; and the answer says nothing about the C++ libraries compiled into MediaPipe, which are judged in the private record. Ask again when `ios/Podfile.lock` changes and on the release candidate. Asked again on 2026-12-31 for the new versions (iOS 0.10.33, Android 0.10.35) at osv.dev, together with the parts whose version the files name (OpenCV 4.13.0, zlib 1.3.2, ICU 78): nothing found; the same three limits hold.

**Older lines below that no longer hold:** the core pin (`d8d63cc`, now `663af469`), the pointers `checks.yml:320` (now `:502`) and `ostinato_release_policy.dart:114` (that switch is gone, O2-091), and the description of the session store, which has changed since; its hardening is followed in the private record.

## 2027-01-02 review of the built app

One AI session of ours built the Android release package (`flutter build apk --release`, debug-signed) from the source and read it. The iOS app is built only in CI and its package was not opened. No device, network capture, live server or store panel was read; the 24 controls above were not recounted.

| Area | What was read | Result |
|---|---|---|
| Permissions | merged manifest of the built package, `tools/verify_merged_manifest_no_camera.py`; `Info.plist` usage texts | Android: internet, microphone, camera, billing, network state, wake lock and the app's own receiver permission; nothing beyond the allow-list |
| Exported components | same manifest | the main activity; one AndroidX receiver guarded by `android.permission.DUMP`. Nothing else is exported, the build is not debuggable |
| Network | manifest, `Info.plist`, strings of the built libraries | no cleartext exception on either system (`targetSdk` 37); no server key in the package; the crash and usage endpoint accepts plain `http` for `127.0.0.1` only |
| Storage | backup rules, `Info.plist`, attack surface section 5 | session in Keystore / Keychain and out of backup, unchanged |
| Logs | `print`, `debugPrint`, `NSLog`, `Log.*` in our own code | fixed words, codes and types. One line printed an error message that could carry a file path: it now prints the type |
| Dependencies | `osv` and `gitleaks` jobs on this change | green |
| Crash reports | `crash_report*.dart` against the server validator at the pinned core commit | same fields; the switch stays closed, and a test now ties it to the crash data entry of the iOS privacy manifest |

Native crashes (Swift, Kotlin, Rust) are not part of the crash record: only Dart errors are.

## Yöntem
- **Tarih ve kaynak sürüm:** ilk denetim 2026-12-03, `main` dalının o günkü hâli; yenileme 2026-12-16, `main` `aec50ee2`. 2026-12-03'te ortak çekirdek kütüphanesi (`motion-core`) uygulamanın pinlediği sürümden okundu; 2026-12-16 yenilemesinde çekirdek `a844e43` sürümünden okundu, uygulama ise `d8d63cc` sürümüne pinlidir (`pubspec.yaml:45`). İkisi arasındaki fark altı dosyadır ve hepsi `docs/` ya da `test/` altındadır (`git diff --stat d8d63cc a844e43`, 2026-12-16'da okundu); alıntılanan sunucu ve paket dosyaları pinde de aynıdır.
- **Çerçeve:** OWASP MASVS, 8 grup ve 24 kontrol (kontrol kimlikleri resmî sayfadan teyit edildi; kontrol metinleri özetlenmiştir, birebir değildir).
- **Bağımlılık taraması:** osv-scanner 2.7.1 (`.github/workflows/security.yml:34-37`; ücretsiz, açık kaynak; osv.dev'e yalnız paket adı ve sürüm gönderilir). Komut `osv-scanner scan -r --config=osv-scanner.toml .` olduğundan depo ağacındaki Dart/Flutter kilitleri, Rust `Cargo.lock` ve `sbom/ostinato.cdx.json` taranır (`security.yml:39`). 2026-12-03 taramasındaki "osv-scalibr 0.5.3" sürümü ve kilit dosyası listesi (uygulama, iki yerel paket, iki araç) bu yenilemede yeniden sayılmadı: doğrulanmadı.
- **Çekirdek kütüphane:** çekirdek kendi deposunda kendi taramasını koşar (çekirdek deposunda `.github/workflows/security.yml` vardır); bu depodaki tarama çekirdeğin kilitlerini kapsamaz. Çekirdek taramasının sonucu bu yenilemede okunmadı: doğrulanmadı.
- **Kapsam dışı / doğrulanmadı:** canlı sunucu ayarları, cihaz üzerinde ağ yakalaması (yapılmadı: `docs/device-day/SEC-OST-01-YAKALAMA.md:3`), derlenmiş ikililer ve cihaz davranışı. Aşağıdaki "geçti" hükümleri kaynak/manifest düzeyindedir; cihaz testi ile doğrulanmamıştır.
- **Sınırlar:** CocoaPods için osv-scanner çıkarıcısı yoktur; Pod bileşenleri araçla taranamadı, elle değerlendirildi (üçüncü taraf bileşen sayısı sınırlıdır). Gradle için kilit dosyası yoktur; tek kaynak SBOM'dur.

## Sonuç (24 kontrol)
| Durum | Sayı (2026-12-03) |
|---|---|
| Geçti | 3 |
| Uygulanmaz | 2 |
| Kaldı | 19 |

Bu sayılar 2026-12-03 değerlendirmesidir; güncel sayım yukarıda, 2026-12-24 bölümündedir. "Kaldı" maddelerinin ayrıntısı bu belgede yer almaz; **ayrıntı özel kayıtta**, bildirim için SECURITY.md'ye bakın.

### Geçti
- **Kimlik ve yetki (AUTH-1):** oturum açma PKCE akışıyla yapılır (çekirdek `packages/motion_account/lib/src/motion_account_runtime.dart:25`); satın alma yetkisi yalnız sunucu doğrulamasıyla verilir (istemci yanıtı kullanıcı, ürün ve tarih bakımından denetler: çekirdek `packages/motion_entitlements/lib/src/supabase_server_adapter.dart:66-90`; sunucu: çekirdek `supabase/functions/motion-verify-purchase/index.ts:74-78`); hesap silme açık onay sözcüğü ister (çekirdek `supabase/functions/motion-delete-account/index.ts:44`). Bu hüküm notludur: ilgili kısıtlar özel kayıtta izlenir. Cihazda uçtan uca doğrulanmadı.
- **Ağ iletişimi (NETWORK-1), manifest düzeyi:** iOS'ta ATS istisnası yoktur (`ios/Runner/Info.plist` içinde `NSAppTransportSecurity` anahtarı bulunmaz) ve Android kaynak manifestinde düz metin trafik izni tanımlı değildir (`android/app/src/main/AndroidManifest.xml`). Birleşik manifestte düz metin özniteliğinin denetimi CI'da yapılmaz (`tools/verify_merged_manifest_no_camera.py` yalnız izin ve özellik kümesini denetler); cihazda ağ yakalaması yapılmadı: doğrulanmadı.
- **Erişimi en aza indirme (PRIVACY-1), manifest düzeyi:** Android kaynak manifestinde yalnız ağ ve mikrofon izni bildirilir; kamera ve depolama izinleri `tools:node="remove"` ile çıkarılır (`AndroidManifest.xml:3-4,16-24`). Birleşik release manifest CI'da tam beyaz listeyle (INTERNET, RECORD_AUDIO, ACCESS_NETWORK_STATE, WAKE_LOCK, BILLING) denetlenir (`.github/workflows/checks.yml:320`, `tools/verify_merged_manifest_no_camera.py:24-31`); bu betik bu yenilemede koşturulmadı, `main` `aec50ee2` için `checks` işinin sonucu yazıldığı anda henüz bitmemişti: doğrulanmadı. iOS'ta kamera kullanım metni tanımlıdır (`Info.plist:51-52`) ve kamera bayrakları kapalıdır (`lib/app/ostinato_release_policy.dart:24,32`); kamera yolu bu sürümde açık değildir. Cihaz testi yapılmadı. **Düzeltme 2026-12-23 (O2-078):** iki kamera bayrağı kaldırıldı; yedi gitar dersinin isteğe bağlı kamera bölümü açıktır. Android ana manifesti CAMERA iznini bildirir (kamera özellikleri zorunlu değil), izin yalnız derste dokununca istenir; depolama izinleri çıkarılmış kalır. Birleşik manifest denetiminin beyaz listesi buna göre değişmelidir.

### Uygulanmaz
- **Yerel kimlik doğrulama (AUTH-2):** biyometri ya da yerel kilit yoktur ve gerekmemektedir.
- **WebView (PLATFORM-2):** uygulamada WebView bileşeni yoktur (`pubspec.lock` taraması; 2026-12-03'te yapıldı, bu yenilemede yeniden koşulmadı: doğrulanmadı).

## Yerel depolama ve çökme yolu
- **Oturum:** iOS'ta Keychain, `first_unlock_this_device` erişilebilirlik sınıfıyla (yedeğe ve başka cihaza gitmez); Android'de plugin'in Keystore destekli varsayılan şifreli depolaması. Şüphe durumunda oturum yalnız bellekte tutulur (`lib/app/session/flutter_secure_value_store.dart:21-25`, `lib/app/session/ostinato_session_storage.dart:14-24`).
- **Android yedeği:** güvenli depolama dosyaları ve `FlutterSharedPreferences.xml` bulut yedeğinden ve cihaz aktarımından çıkarılmıştır (`android/app/src/main/res/xml/backup_rules.xml`, `data_extraction_rules.xml`; OST-197).
- **Diğer yerel dosyalar** (yaş kapısı, üyelik yanıtı önbelleği, çalışma kayıtları, veli izni cihaz jetonu) uygulama destek klasöründe, ek şifreleme olmadan durur; sertleştirme iç kayıtta izlenir (`lib/app/age_gate_store.dart:18`, `lib/app/membership_record_store.dart:30`, `lib/app/parental_consent/consent_token_store.dart:33`). 13 yaş altı veli yolu her derlemede kapalıdır ve bayrağı yoktur (O2-091).
- **Çökme kaydı:** üretimde kapalıdır; rıza reddedilmiş ve gönderici ağa hiçbir şey göndermez (`lib/app/crash_report/crash_report_release.dart`, bayrak `ostinatoCrashReportSenderConfigured` kapalı).
- **Mikrofon:** ses cihazda işlenir, yüklenmez; kullanım metni bunu söyler (`ios/Runner/Info.plist:49-50`). Bunu kanıtlayacak ağ yakalaması yapılmadı: **doğrulanmadı**.

## Bağımlılık açıkları
- `osv-scanner.toml` içinde şu an **muafiyet yoktur**: iki süreli muafiyet (guava ve protobuf-javalite geçişli paketleri) OST-186 ile kaldırıldı; Gradle kısıtı güvenli sürümleri zorlar (`osv-scanner.toml:15-17`). Yeni muafiyet dört kurala uymak zorundadır (`osv-scanner.toml:3-11`).
- `main` `aec50ee2` üzerinde `security` işi başarılı bitti ([koşu 49778048420](https://github.com/kocakkmustafa/ostinato/actions/runs/49778048420), `security`, success, head `aec50ee2`). Bu, taramanın o gün bilinen açık bildirmediği anlamına gelir; yüksek/kritik sayısı bu yenilemede yeniden elle sayılmadı.
- Orta/düşük: 2026-12-03'te yalnızca geliştirme aracında bulunmuştu; bu yenilemede yeniden sınıflandırılmadı: doğrulanmadı.
- OSV'de Pub ekosistemi kaydı seyrektir: açık bulunmaması güvenli olduğu anlamına gelmez.

## Tarama kurulumu
- **Bağımlılık:** `.github/workflows/security.yml` işi `osv`; her push (`main`), her çekme isteği ve haftalık zamanlama (`security.yml:9-15`). İkili sürüm sayfasından indirilir ve SHA-256 ile doğrulanır (`security.yml:32-35`); üçüncü taraf eylem kullanılmaz.
- **Sır:** işi `gitleaks`, tüm git geçmişi (`fetch-depth: 0`), bulunan değerler günlüğe yazılmaz (`--redact`) (`security.yml:50-60`). Yapılandırma `.gitleaks.toml`: varsayılan kural kümesi ve tek muafiyet (yalnız `generic-api-key`, yalnız `assets/l10n/<dil>.json`, değerin tamamı 16 haneli onaltılık). Bu muafiyetin sınırı ve kalan riski dosyada yazılıdır (`.gitleaks.toml:9-14`); sınama `tools/test_gitleaks_l10n_allowlist.py`, CI'da `security.yml:62-69`.
- **Bekçi:** `tools/check_workflow_hardening.py` muafiyetlerin sayısını ve alanlarını her çekme isteğinde denetler (`osv-scanner.toml:3`, `.gitleaks.toml:3-4`); kapı kümesi `tools/run_gates.sh:174`.
- **Lisans ve SBOM:** `.github/workflows/licenses.yml` işi `sbom/ostinato.cdx.json` dosyasını okur; SBOM yeniden üretilmezse kırmızı olur (`licenses.yml:7`).
