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

## EN reviewer notes: App Review note for 2.0

Written on 2026-12-23 from app main `a9064d32` and read again the same day on
`3b91ede1` (version 2.0.0; app main `cb134ffc` with O2-095, O2-096, O2-143, O2-145
and O2-146); every older version of this note is void. The note of 1.0.3 is separate and stands on
`release/1.0.3`. Draft: nothing is entered in App Store Connect. The steps were
read in the code; nobody has walked them with a finished store package on a phone.

Before it is entered:

- **Limit.** Apple allows 4,000 **bytes** in the Notes field
  ([Platform version information](https://developer.apple.com/help/app-store-connect/reference/platform-version-information/)).
  This text has 3,959; the line below must fit as well.
- **Demo account: the founder's step.** The line `[DEMO ACCOUNT LINE - founder only]`
  holds the place. Only the founder decides whether an account is given, and
  enters it in App Store Connect. No name and no password in this repository.
- **Counts** come from `python3 tool/count_lessons.py`; run it again on the final commit.
- **What the app itself says about the camera.** The welcome page says "This
  version does not use the camera." The old posture lessons can still be opened up
  to their closed camera part. The CAMERA section says so openly. If the app text
  changes, change it here.
- **The server half** of the restore sentence (O2-052) must be live before the
  note is sent; it is merged, its roll-out is a separate step. The same holds for
  the age table of O2-057, on which the age sentence under MEMBERSHIP PAGE stands.

Sections that change only if a later task opens something. These lines are not
part of the note and promise nothing:

| Section | Closed today | Row |
|---|---|---|
| CAMERA | camera lessons (`ostinatoCameraLessonsOpen`) and the old posture lessons (`ostinatoCameraPracticeAvailable`) | O2-075 to O2-078 |
| ACCOUNT, "Under 13" | parent path under 13 (`ostinatoParentalConsentEnabled`) | O2-057 |
| ACCOUNT | the age question at every start for an account without a stated age (`ostinatoAgeQuestionAtOpening`); today only the account and membership pages ask | O2-057 |
| WITHOUT AN ACCOUNT | progress sync; today progress stays on the phone (`ostinatoProgressSyncAvailable`) | O2-088, O2-089, O2-091 |
| MICROPHONE | crash reports, without sound (`ostinatoCrashReportSenderConfigured`) | O2-098 |
| ABOUT, BLUETOOTH | piano and the music keyboard by cable and Bluetooth (`ostinatoMidiKeyboardAvailable`, `ostinatoMidiBluetoothAvailable`) | O2-161 to O2-167 |
| ABOUT | singing course | O2-154 to O2-158 |

```text
ABOUT
Ostinato teaches guitar and ear training, in 14 languages. Guitar: 269 lessons and 5 level tests. Ear training: 69 lessons and 2 level tests.

FIRST START
Tap "Start", then "Skip" on "How do you want to start?". The home screen shows a microphone lesson with "Play", a "Tools" shelf and three main buttons: "Another practice", "My path" and "Setup". "Tap the rhythm" on the start page is a short exercise by touch only.

WITHOUT AN ACCOUNT
Free without signing in: the tuner, level 1 of the guitar course (49 lessons and a test) and level 1 of ear training (33 lessons and a test). Modules open one after another. Lesson titles of all levels are visible.

MEMBERSHIP PAGE (two ways, no sign-in needed)
1. Home > "Setup" > "Membership".
2. Home > "My path" > tap an open lesson, for example the first one, to open the lesson list > under "Level 2" open "Module 5" > tap "One-minute changes: the method". The module is shown as locked, but the tap opens the membership page.
Once the App Store returns the products, the page shows the monthly and yearly plans with their prices and the renewal terms. It also has "Restore purchases", "Manage subscription in the store", "Terms of Use", "Privacy Policy" and a link to the store's refund page. "Choose" and "Restore purchases" ask a signed-out user to sign in first. An account without a stated age is asked for birth month and year before it can buy. Our server checks a purchase before the later levels open. For members, too, modules open one after another.

ACCOUNT
Home > "Setup" > "Account": sign in, or create an account with e-mail and password. A new account is confirmed by e-mail first. Sign-up asks for birth month and year. Under 13 no account can be created; that answer closes sign-up on the device. From 13 up to the age of digital consent in the user's country, a parent or guardian must approve by e-mail before account features open. This does not block buying a membership; the App Store's family controls apply. When signed in, "Delete Yula Lab account" is on the same page. Deleting does not cancel a store subscription; the dialog says so. To use that subscription with a new account, tap "Restore purchases" on the membership page.
[DEMO ACCOUNT LINE - founder only]

MICROPHONE
It is used by the tuner, measured lessons, the clapping parts of the ear training level tests, the microphone setup and the note observation tool ("Another practice" > "Guitar · Courses"). It starts only after a tap, and iOS asks for permission first. On the start page, "Clap lessons with the microphone" can ask for this permission in advance; it does not listen there. Sound is processed on the device and not sent. Nothing is recorded, unless the user turns on "Listen to my own recording" in Settings. That is off by default; when it is on, the last practice run (at most its first 3 minutes) is kept on the device and deleted at the next run, on leaving the lesson or the app or, after an unexpected close, when the app next opens. Leaving the screen or the app stops the microphone. Without permission, self-check lessons still work.
Test without an instrument: Home > "Another practice" > "Ear training" > under "Level 1", in "Module 1" (already open), tap "Clap with the metronome" > "Start". Allow the microphone if asked, and clap with the click.

CAMERA
Camera practice is switched off in this version, also for members, and the app does not ask for camera access. The welcome page says so. Two setup lessons planned for the camera use a checklist instead. Older posture lessons can still be read, but "Begin the setup check" in them only says that the session will open in a future update. They are under "Another practice" > "Open the library" > "Sitting posture" under "EXPLORE LESSONS", and "Another practice" > "Guitar · Courses" > "Foundations".

BLUETOOTH
The package holds a permission text for a music keyboard. That feature is closed; the app does not use Bluetooth or ask for it.
```

### Prepared for O2-078, not part of the note

The camera lessons are closed on this base. When O2-078 is merged, this text takes
the place of the CAMERA section above, the CAMERA row leaves the table, the point "What the
app itself says about the camera" is written again, and the bytes are counted again. The text is the one on the O2-078 branch; read it
against the merged app first, screen by screen.

> Seven guitar lessons have an optional camera part. In the sitting lesson it can give a hint when the player leans away from the first position; in the others the front camera is only a mirror for the hands. There is no score. iOS asks for permission after a tap on the camera button in the lesson, never before. Images are processed on the device. Every lesson can be finished without the camera.
> To see it: "Another practice" > "Guitar · Courses" > "Foundations" > a posture page > "Open the sitting lesson" > "Start with the camera".

The microphone judgement of single notes (O2-070, O2-079) has no prepared text
here: its limits are not decided yet. The MICROPHONE section says only what is
open today.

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
