# Ostinato yayın inceleme taslağı — 21 Ekim 2026 (satış notu 25 Ekim 2026; Core R4.3 pini 30 Ekim 2026)

Bu dosya yerel submission taslağıdır. App Store Connect'e kaydetme, build
upload, submit veya yayın kararı değildir. İmza/paket kanıtı model veya fiziksel
öğretim kabulünü kapatmaz. Tam öğretim hedefi sürer; yazılı ders ve model destek
sınırları ayrı anlatılır.

## Kaynak ve aday

Bu taslak hazırlanırken ürün kaynağı `8e98440ec8ccbb59c462e74de63b623bbd608018`, public
Core pin `d69e10786e2f1cd509b9eeadeb3ef6ea42d93b5d` idi. 14 sunum dili ve 128
yazılı ders kaynakta bulunur. `8e98440` kaynağında analyzer, readonlyformat ve
gerçek manifest kontrolü ile 38 host testi kabul edildi: 38 PASS, 0 FAIL,
0 SKIP, 0 UNRUN. Önceki kaynakların PASS sayıları bu 38'e eklenmez. Bu yerel
metadata değişikliğinin final kaynak kimliği ayrı raporda bağlanır; 38 testin
ölçülen kaynağı `8e98440` olarak kalır. Bu, native paket veya cihaz kabulü değildir.

Tarihsel App Store IPA `1.0.0(4)`, runtime `73b05164`;
SHA256 `2b3bb71bffde11833d2f30f44f4f9d6ff9158a9952e769101615824d9858b1d6`.
Mevcut dağıtım paketi korunur; yalnız EN/TR native izin çevirileri ve eski
kurs baytlarını içerir. Yeni 14 dil/tema/eğitim kaynağının paketi değildir.
Development IPA ve eski export hata makbuzu da tarihsel olarak korunur.

Bu aday için yeni native archive/package veya fiziksel cihaz kabulü yoktur.
Eski arşivin yeniden export edilmesi yeni kaynak içeriğini eklemez. Ayrı
normal ortak native kuyruğu ve yetkili paket fazı gerekir. Yeni credential,
build, imza, export veya upload bu taslakla yetkilendirilmez. Mağazada build4
çakışması güncel panelde doğrulanmamıştır.

## EN reviewer notes: App Review note for 1.0.3

Written again on 2026-12-23 from the source of `release/1.0.3`; every older
version of this note is void. This is the only place of the note. Draft:
nothing is entered in App Store Connect. The steps were read in the code and in
its tests; nobody has walked them with a finished store package on a phone.

Before it is entered:

- **Limit.** Apple allows 4,000 **bytes** in the Notes field
  ([Platform version information](https://developer.apple.com/help/app-store-connect/reference/platform-version-information/)).
  This text has 3,275; the line below must fit as well. If the text of the
  request for a fast review goes into the same field, count both together.
- **Demo account: the founder's step.** The line `[DEMO ACCOUNT LINE - founder only]`
  holds the place. Only the founder decides whether an account is given, and
  enters it in App Store Connect. No name and no password in this repository.
  Take the line out, or replace it with "Demo account: see Sign-In Information."
- **Depends on the microphone repair (#507):** under REPAIRED, point 1. Without
  that repair the point goes out, and the MICROPHONE section with its test must
  not be sent either. The other sections do not depend on it.
- **Depends on the account repair (#503):** under REPAIRED, point 2. It goes in
  only when signed-in starts of the final content have been seen; else take it
  out and make point 3 point 2.
- **What the app itself still says.** The welcome pages speak of camera setup
  lessons, and the old posture lessons can be opened up to their closed camera
  part. The CAMERA section says so openly. If the app text changes, change it here.

```text
ABOUT
Ostinato teaches guitar and ear training on iPhone, in 14 languages. Guitar: 235 lessons and 5 level tests. Ear training: 48 lessons and 2 level tests.

WITHOUT AN ACCOUNT
On the first start tap "Continue" twice, then "Open the library". Free without signing in: the tuner, level 1 of the guitar course (39 lessons and a test) and level 1 of ear training (24 lessons and a test). Modules open one after another, for members too.

MEMBERSHIP PAGE (two ways, no sign-in needed)
1. Home > Settings (gear icon) > "Membership".
2. Home > "Guitar" > "Guitar course" > under "Level 2" open "Module 5" > tap "One-minute changes: the method". The module looks locked, but the tap opens the membership page.
Once the App Store returns the products, the page shows the monthly and yearly plans with their prices and the renewal terms. It also has "Restore purchases", "Manage subscription in the store", "Terms of Use" and "Privacy Policy". "Choose" and "Restore purchases" ask a signed-out user to sign in first. Our server checks a purchase before the later levels open.

ACCOUNT
Settings > "Account": sign in, or create an account with e-mail and password. A new account is confirmed by e-mail first. Sign-up asks for birth month and year. Under 13 no account can be created. From 13 up to the age of digital consent in the user's country, a parent or guardian must approve by e-mail before account features open. This does not block buying a membership; the App Store's family controls apply. When signed in, "Delete Motion account" is on the same page. This does not cancel a store subscription; the dialog says so.
[DEMO ACCOUNT LINE - founder only]

MICROPHONE
It is used by the tuner, "Measured" lessons, clapping parts of the ear training tests, the microphone setup and the note observation tool on the Guitar page. It starts only after a tap, and iOS asks for permission first. Sound is processed on the device and not sent. Nothing is recorded, unless the user turns on "Listen to my own recording" in Settings. It is off by default; when on, the last practice run stays on the device until the next run or until the lesson is closed. Leaving the screen or the app stops the microphone. Self-check lessons work without permission.
Test without an instrument: Home > "Ear training" > "Level 1", "Module 1" > "Clap with the metronome". A setup with four steps opens first; each can be skipped. Tap "Done", then "Start", allow the microphone and clap with the click.

CAMERA
Camera practice is off in this version, also for members, and the app does not ask for camera access. The welcome pages still mention the camera for a few setup lessons. Those posture lessons ("Explore lessons" on the home screen, "Foundations" on the Guitar page) can be read; their camera part is closed.

REPAIRED IN 1.0.3
1. On iPhone the microphone did not start. Steps: open the app without signing in, tap "Tuner", tap "Start with permission", allow the microphone. The tuner now measures the room for a moment and then listens.
2. The app could stay on "Checking account..." after a restart. Steps: sign in, close the app fully, open it again. With an internet connection the home screen now opens.
3. The Voice and Piano sections, which were not ready, are no longer on the home screen.
```

## Gizlilik formu taslağı ve paket kontrolü

- Support: <https://yulalab.com/support>
- Privacy: <https://yulalab.com/privacy/motion>
- Uygulama dışı hesap silme adayı:
  <https://yulalab.com/privacy/motion#motion-account-deletion>
- Apple source manifesti: EmailAddress, Name, UserID, OtherDiagnosticData,
  CoarseLocation, OtherDataTypes; altısı AppFunctionality, linked, tracking=false.
- Kamera/mikrofon ve yerel ilerleme için bu yolda cihaz dışına collection
  bildirilmez. Auth/provider günlükleri yerel RAM işlemiyle karıştırılmaz.
- Tarihsel IPA4 içinde dokuz privacy manifesti vardır; root manifest güncel
  kaynakla byte eşleşir. Bu, yeni adayın SDK arşiv raporu veya mağaza formu
  kabulü değildir; yeni yetkili pakette envanter tekrar bağlanır.
- `ITSAppUsesNonExemptEncryption` mevcut pakette belirtilmemiş. Export compliance
  sorusu App Store Connect'te gerçek kullanılan kriptografi kapsamına göre
  sahibi tarafından cevaplanmalı; otomatik varsayılan yanıt uydurulmaz.
- Provider saklama süresi/silme politikası, güncel runtime ağ davranışı ve store
  formunun kaydedilmesi henüz kapalı değildir.

## Hesap, abonelik ve restore kabul ayrımı

| Alan | Mevcut kanıt | Açık kapanış |
|---|---|---|
| Konuk ders akışı, hesap kapsamlı yerel ayrım | Önceki host/widget testleri | Signed pakette kullanıcı cihazı kontrolü |
| Gerçek mevcut hesap giriş/çıkış | Kaynak ve host kanıtı | Kullanıcı mevcut test hesabıyla güvenli giriş; parolayı sohbet/rapora verme |
| Hesap silme | Kaynak ve başarısızlık/yerel temizlik testleri | Kalıcı silme ayrı açık onay ister; mevcut gerçek hesap silinmez |
| Satış/üyelik/restore | Satış açık (kurucu kararı 2026-10-23); Core R4.3 `5b15308` pini (R4 + boş e-posta koruması ve Motion+ fayda metni; 13–17 satın alma: mağaza aile denetimi, OST-K1; aday `89764c1` 1.0.0+8), paywall A ve ücretli ders kapısı host testleriyle | Gerçek StoreKit/Play sandbox satın alma, restore, deneme ve iptal: `SALES-OPEN-REVIEW-AND-SANDBOX.md` §5 S1–S17 (kullanıcı/yönetim yürütür) |
| Reviewer erişimi | Konuk yolu ve bu adımlar | Final cihaz yürüyüşü; gerekiyorsa mevcut demo hesabı güvenli ASC alanında |

Apple/Google sandbox satın alma, yeni hesap/credential veya üretim ödemesi bu
belgeyle yetkilendirilmez. Satış yüzeyini sahte restore başarısı ile
kapatmayın; gerçek hesabın varlığını da sentetik testten çıkarmayın.

## Ekran taslakları

`tools/evidence/store_review_capture_test.dart`, gerçek paketli ders varlıkları
ve üretim widget'larıyla TR/EN kütüphane, gitar yolu/ilk dersi ve piyano05 destek
sınırını render eder. Çıktılar host widget DRAFT'tır; native simülatör/telefon
veya mağaza kabulü değildir. Taze boş konuk kapsamı kullanır; sahte sensör,
sahte model, sahte ilerleme veya kullanıcı verisi yoktur.

```sh
OSTINATO_STORE_CAPTURE_DIR=/absolute/dedicated/evidence/folder \
  flutter test --no-pub --concurrency=1 \
  tools/evidence/store_review_capture_test.dart
```

1206×2622 PNG, Apple'ın Dynamic Island medium tablosundaki bir ölçüdür.
Güncel resmi gereksinim ve saydamlık kuralı:
<https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/>.
Final yükleme öncesi alpha kanalı, native arayüzle eşlik, locale ve güncel ASC
kabulü doğrulanmalıdır. 16 Ağustos tarihsel PNG'leri güncel kaynak diye kullanmayın.
Bu runtime iPhone-only (`UIDeviceFamily=[1]`); iPad destekleniyor gibi davranmayın.

## Yayın öncesi açık kapılar

1. Yeni exact kaynak için ayrı yetkili native archive/package ve gerçek
   imza/profile/hash/asset/locale readback; eski IPA4 güncel aday yerine geçmez.
2. ASC mevcut oturum/build4, privacy formu, reviewer kişi alanları ve doğru
   export-compliance cevabı; kaydetme/yükleme/submit ayrı yetkiyle.
3. Signed pakette gerçek hesap/izin/background/yerel kayıt yürüyüşü; önceki
   OS cihaz erişim reddi başka araçla aşılmaz. Kullanıcı cihazda tamamlayabilir.
4. Harici uzman incelemesi ilk prototipin zorunlu kapısı değildir. AI sahibi
   yalnız gerçekten incelediği video bölümlerini ve özgün yazılı dersleri
   kaydeder. Bu, uzman onayı veya fiziksel öğrenme başarısı değildir. Gerçek
   mikrofon/cihaz sınırları açık kalır; GuitarSet train overlap bağımsız
   doğruluk kanıtı sayılmaz.
5. İlk üç kabul grubu ve açık final yayın kararı kapanmadan store upload yok.
6. iOS/Android yerel (native) testleri yerelde koşulur; CI bunları koşmaz
   (Actions dakikası sınırlı, Yönetim 2026-11-03). Aday commit'te:
   iOS `cd ios && xcodebuild test -workspace Runner.xcworkspace -scheme Runner
   -destination 'id=<Ostinato simülatörü>' -only-testing:RunnerTests`
   (önce `flutter build ios --config-only --simulator`); Android
   `cd android && ./gradlew :app:testDebugUnitTest` (önce
   `flutter build apk --config-only`). Sonuç ve düşen test varsa nedeni
   sürüm PR'ına yazılır.

Kaynaklı kapanış yalnız gerçekten çalışan kontrollerle yapılır. Bu belge
mağaza onayını garanti etmez.
