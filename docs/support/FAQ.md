# Ostinato support FAQ (source text)

This file is the source text for the public Ostinato support page of Yula Lab. The website team publishes it; the website is built in another repository.

- Languages: English and Turkish are written here. The other 12 app languages are not written in this file.
- Checked against: `main` `22a0930d`, app version `2.0.0+13` (`pubspec.yaml:19`). The shared account code (repository `motion-core`, pinned at `d8d63cc9` in `pubspec.yaml:45`) is written below as `core:`; the paths after `core:` are inside `packages/motion_account/lib/src/`.
- The `Source:` lines under each answer are for maintainers. They are not part of the public page. Do not publish them.
- Rule: an answer is changed in the same pull request as the behaviour it describes.
- Lesson numbers are not written here on purpose: the count lives in `tool/count_lessons.py` and a gate watches README and store text.

---

## 1. What is Ostinato, and which instruments and courses are open?

**EN.** Ostinato is a music practice app by Yula Lab. The microphone listens to the notes you play and the rhythms you clap and shows what it heard. In this version the guitar course and the ear training course are open, and the tuner is available. The voice and piano courses are not open in this version. The number of lessons is shown in the app.

**TR.** Ostinato, Yula Lab'ın müzik pratiği uygulamasıdır. Mikrofon çaldığın notaları ve alkışladığın ritimleri dinler, ne duyduğunu gösterir. Bu sürümde gitar kursu ve kulak eğitimi kursu açıktır, akort aleti de kullanılabilir. Ses (vokal) ve piyano kursları bu sürümde açık değildir. Ders sayısı uygulamanın içinde gösterilir.

Source: `lib/app/ostinato_release_policy.dart:14` (`ostinatoOpenInstruments = {'guitar'}`), `:21` (ear training open), `lib/app/screens/library_screen.dart:219-225` (tuner entry), `lib/app/screens/v1_home_copy.dart:20-23` (what the microphone listens to). Lesson count: `python3 tool/count_lessons.py` run on this main, output not copied here.

## 2. Is Ostinato on the App Store and Google Play?

**EN.** Ostinato is offered in the App Store. Whether it is offered for your device and country is shown on the store page of your phone's store.

**TR.** Ostinato App Store'da sunulur. Cihazında ve ülkende sunulup sunulmadığı, telefonunun mağaza sayfasında görünür.

Source: `docs/store/listing.json:58` (`$urlWhy`: the live App Store record read back on 2026-12-03, version 1.0.2). Google Play listing state and whether 2.0 is public: not verified.

## 3. Does Ostinato replace a teacher?

**EN.** No. Ostinato is a practice tool: it listens to what you play and shows what it heard. No music teacher has signed off the lesson content, and the app says so ("No outside expert has reviewed the lessons."). It works next to lessons with a teacher.

**TR.** Hayır. Ostinato bir pratik aracıdır: çaldığını dinler ve ne duyduğunu gösterir. Ders içeriğini bir müzik öğretmeni onaylamış değildir ve uygulama bunu söyler ("Dersleri dışarıdan bir uzman gözden geçirmedi."). Bir öğretmenle yapılan çalışmanın yanında kullanılabilir.

Source: `lib/app/screens/settings_copy.dart:14-22` (the honest label), shown in the lesson reader at `lib/app/practice/loop/v1_lesson_reader_screen.dart:391`.

## 4. What is free, and what needs a membership?

**EN.** In the guitar course and the ear training course, level 1 is free. Later levels need a membership. The tuner is free. You can use the free lessons without an account. An account is needed to start a membership or to restore one. A membership belongs to your account, so it is valid on every device where you sign in.

**TR.** Gitar kursunda ve kulak eğitimi kursunda 1. seviye ücretsizdir. Sonraki seviyeler üyelik ister. Akort aleti ücretsizdir. Ücretsiz dersleri hesapsız kullanabilirsin. Üyelik başlatmak ya da geri yüklemek için hesap gerekir. Üyelik hesabına bağlıdır, bu yüzden giriş yaptığın her cihazda geçerlidir.

Source: `lib/app/course_access.dart:15-18` (free stage `s1` per course), `:25-33` (a lesson outside the free stages is paid), `lib/app/screens/library_screen.dart:219` (tuner "a free tool"), `lib/app/membership_copy.dart:6-10` (membership tied to the account, works on every device where you sign in). Practice without an account: `lib/app/practice/loop/practice_progress_store.dart:259-268` and `lib/app/screens/settings_screen.dart:506-512` keep a local record when there is no account id. No sign-in is needed before the first screen: the identity gate admits a signed-out user as a guest (`core:motion_identity_gate.dart:250-257,266-269`, wrapped around the app at `lib/main.dart:76`), and free lessons open in that state (`lib/app/course_access.dart:64-66`).

## 5. How do I restore a purchase?

**EN.** Open the membership page and tap "Restore purchases". Sign in first with the account you want the membership on: the app asks you to sign in or create an account before it restores. If you deleted the account you bought the membership with, the app may ask you to choose this button to use the store subscription with your account: it moves the membership to the account you are signed in with now.

**TR.** Üyelik sayfasını aç ve "Satın almaları geri yükle"ye dokun. Önce üyeliğin olmasını istediğin hesapla giriş yap: geri yüklemeden önce giriş yapmanı ya da hesap oluşturmanı ister. Üyeliği satın aldığın hesabı sildiysen uygulama, mağaza aboneliğini hesabında kullanmak için bu düğmeye dokunmanı isteyebilir: düğme üyeliği şu an giriş yaptığın hesaba taşır.

Source: `lib/app/ostinato_membership_page.dart` (`_restore`, sign-in first; the button is at the end of the plan list), `lib/app/membership_copy.dart` (`restoreRequired`, server answer 409 `purchase_restore_required`). Label text comes from Core (`MotionAccountString.restorePurchases`, Turkish at `core:motion_account_localizations.dart:1427`).

## 6. How do I cancel my subscription?

**EN.** Subscriptions are managed by the store, not by the app. On the membership page, tap "Manage subscription in the store": it opens the subscription page of the App Store or Google Play, where you can cancel. Deleting your account does not cancel a store subscription; cancel it in the store as well.

**TR.** Abonelikleri uygulama değil mağaza yönetir. Üyelik sayfasında "Mağazada aboneliği yönet"e dokun: App Store ya da Google Play'in abonelik sayfasını açar, iptali orada yaparsın. Hesabını silmek mağaza aboneliğini iptal etmez; onu mağazada ayrıca iptal et.

Source: `lib/app/ostinato_membership_page.dart:32-39` (store subscription URLs by platform), `:695-700` (button; label `core:motion_account_localizations.dart:1459-1460`); account deletion text `core:motion_account_localizations.dart:1557-1559`.

## 7. The app says my purchase is linked to another account

**EN.** The message is: "This purchase is linked to another account. To use it, sign in with the account you bought it with." The store purchase was first used on a different Yula Lab account. Sign in with that account and the membership is available there. The app opens nothing else from this message.

**TR.** Mesaj şöyle: "Bu abonelik başka bir hesaba bağlı. Kullanmak için satın aldığın hesapla giriş yap." Mağaza satın alımı daha önce başka bir Yula Lab hesabında kullanılmış. O hesapla giriş yaparsan üyelik orada kullanılabilir. Bu mesaj uygulamada başka bir şey açmaz.

Source: `lib/app/membership_copy.dart:36-41` (ticket OST-189, server answer 409 `purchase_account_conflict`), shown at `lib/app/ostinato_membership_page.dart:633-634`, set at `:552-556`. How the server picks the "first" account: edge function not in this repo, not verified; the answer keeps to what the message says.

## 8. Is my audio sent anywhere? When does the app use the microphone?

**EN.** The app asks for microphone permission the first time something is measured (setup, tuner or lesson). While you practise, the microphone listens to the notes you play and the rhythms you clap. The app's own text says audio is processed on this device and is not uploaded or sent. What you play is not recorded, with one exception that is off by default: in Settings you can turn on listening back to your own recording. If you turn it on, one practice run is saved as a temporary audio file (WAV) in this device's temporary storage. The file is deleted when the next run starts, when a run fails or is abandoned, when you leave the lesson, and when the app goes to the background. If the app closes unexpectedly, leftover files are removed the next time the app opens. The app's own text says the file is not uploaded. The app's own text says that stopping, leaving the screen, changing account or moving the app to the background closes the microphone. If the app cannot confirm that the microphone closed, it says so and asks you to check the phone's microphone indicator and to close the app if the indicator stays on. Without microphone permission you can still read the lessons and use the self-checks.

**TR.** Uygulama mikrofon iznini, bir şey ilk kez ölçüldüğünde (kurulum, akort aleti ya da ders) ister. Pratik yaparken mikrofon çaldığın notaları ve alkışladığın ritimleri dinler. Uygulamanın kendi metni sesin bu cihazda işlendiğini, yüklenmediğini ve gönderilmediğini söyler. Çaldığın kaydedilmez; varsayılan olarak kapalı tek bir istisna vardır: Ayarlar'dan kendi kaydını dinlemeyi açabilirsin. Açarsan bir pratik turu, bu cihazın geçici alanında geçici bir ses dosyası (WAV) olarak tutulur. Dosya sonraki tur başladığında, bir tur hata verdiğinde ya da yarıda bırakıldığında, dersten çıktığında ve uygulama arka plana alındığında silinir. Uygulama beklenmedik biçimde kapanırsa artakalan dosyalar bir sonraki açılışta silinir. Uygulamanın kendi metni dosyanın yüklenmediğini söyler. Uygulamanın kendi metni, durdurmanın, ekrandan çıkmanın, hesap değiştirmenin ya da uygulamayı arka plana almanın mikrofonu kapattığını söyler. Uygulama mikrofonun kapandığını doğrulayamazsa bunu söyler; telefonun mikrofon göstergesine bakmanı, gösterge açık kalırsa uygulamayı kapatmanı ister. Mikrofon izni olmadan da dersleri okuyabilir ve öz-kontrolleri kullanabilirsin.

Source: `lib/app/screens/v1_home_copy.dart:20-23` and `lib/app/screens/settings_copy.dart:9-12` (the app's own wording), `ios/Runner/Info.plist:50` (iOS permission text), `lib/app/audio/mic_permission_gate.dart:53-68` (permission request), `lib/app/practice/own_recording/own_recording.dart:11-20` (temporary WAV, deletion points, sweep at launch, called at `lib/main.dart:50`; the "closure not confirmed" texts are in `lib/app/app_message_ids.dart:767,3516,6632,9408`), `lib/app/practice/own_recording/own_recording_preference.dart:6,22` (off by default), `lib/app/screens/settings_screen.dart:401-410,455-470` (the switch). Limits of the proof, from `docs/store/PRIVACY-DECLARATIONS-2.0.md:28`: the test `test/ost_p0_02_egress_test.dart` finds no network call in the audio and practice sources and none while a fake microphone runs, but it does not cover native code, isolates or plugins, and no on-device capture was done. That is why the answer quotes the app's own statement per item and carries no blanket claim.

## 9. The app did not hear me

**EN.** Open Settings and tap "Microphone health". It shows whether microphone access is on and what usually helps. Common hints the app gives: if access is off, allow it in the phone's Settings; if Voice Isolation filters your instrument, set Mic Mode to Standard in Control Center (iPhone); if a headset microphone is in use, unplug the headset or turn off Bluetooth, because the phone's own microphone hears you better; bring the phone closer to where you play, or move it a little away if the sound distorts; lower the app volume or use headphones if the app's own sound reaches the microphone; move somewhere quieter if the room is noisy; play fast or close notes one by one. The setup wizard also measures the delay separately for speaker, wired headphones and Bluetooth.

**TR.** Ayarlar'ı aç ve "Mikrofon sağlığı"na dokun. Mikrofon erişiminin açık olup olmadığını ve genellikle neyin işe yaradığını gösterir. Uygulamanın verdiği başlıca ipuçları: erişim kapalıysa telefonun Ayarlar'ından izin ver; Ses Yalıtımı enstrümanını süzüyorsa Denetim Merkezi'nde Mikrofon Modu'nu Standart yap (iPhone); kulaklık mikrofonu kullanılıyorsa kulaklığı çıkar ya da Bluetooth'u kapat, çünkü telefonun kendi mikrofonu seni daha iyi duyar; telefonu çaldığın yere yaklaştır, ses bozuluyorsa biraz uzaklaştır; uygulamanın kendi sesi mikrofona giriyorsa sesi kıs ya da kulaklık tak; ortam gürültülüyse daha sessiz bir yere geç; hızlı ya da birbirine yakın notaları tek tek çal. Kurulum sihirbazı gecikmeyi hoparlör, kablolu kulaklık ve Bluetooth için ayrı ölçer.

Source: `lib/app/screens/settings_screen.dart:125-132` (button to `MicrophoneHealthScreen`), `lib/app/practice/setup/mic_health_copy.dart:11-39`, hints in `lib/app/practice/loop/hearing_hint_copy.dart:12-52`, `lib/app/practice/setup/setup_wizard_screen.dart:56-60` (Bluetooth warning), `lib/app/practice/setup/latency_calibration.dart:38` (three routes).

## 10. What do the camera lessons do? Is the camera needed?

**EN.** The camera is optional, and every lesson can be done without it. In a few guitar lessons it works as a mirror for your hands. In the sitting lesson it can give a hint when your upper body leans away from how you first sat. The app asks for permission when you start the camera in such a lesson. The image is processed on your phone; Ostinato never saves it and never sends it. When the camera part of the sitting lesson runs to its end, a short summary is saved on your phone and is not synced: the date, the length, how many readings were taken and how many of them showed a lean. In Settings, "Delete camera summaries" removes them; "Reset lesson progress" removes them too. If you said no to the permission, tick the checklist instead; you can change the permission in the phone's settings.

**TR.** Kamera isteğe bağlıdır; her ders kamerasız da yapılabilir. Birkaç gitar dersinde ellerin için ayna olur. Oturuş dersinde, gövden ilk oturuşuna göre eğildiğinde ipucu verebilir. Uygulama izni, böyle bir derste kamerayı başlattığında ister. Görüntü telefonunda işlenir; Ostinato onu asla kaydetmez, asla göndermez. Oturuş dersinin kamera bölümü sonuna kadar çalışınca kısa bir özet telefonuna kaydedilir ve eşitlenmez: tarihi, süresi, kaç okuma yapıldığı ve bunların kaçında eğilme görüldüğü. Ayarlar'daki "Kamera özetlerini sil" bunları siler; "Ders ilerlemesini sıfırla" da siler. İzin vermediysen kontrol listesini işaretlemen yeterlidir; izni telefonun ayarlarından değiştirebilirsin.

Source: `lib/app/screens/v1_home_copy.dart` (`cameraBody`), `lib/app/screens/settings_copy.dart` (`cameraBody`, `cameraDelete`, `progressResetBody`), `lib/app/practice/camera/camera_lesson.dart` (the seven lessons), `lib/app/session_store.dart` (the summary), `ios/Runner/Info.plist` (`NSCameraUsageDescription`). That the image is never saved or sent was read in our code and in the native camera code (2026-12-23) and is guarded by `test/o2_078_camera_image_promise_test.dart`; no network capture was made on a phone. The answer speaks of the image only. The summary is a local file and no code sends it.

## 11. Which languages does Ostinato have?

**EN.** Ostinato has 14 languages. English and Turkish are the source languages. The translations of the other twelve languages have not been reviewed by native speakers. You can change the language in Settings.

**TR.** Ostinato 14 dilde sunulur. İngilizce ve Türkçe kaynak dillerdir. Diğer on iki dilin çevirileri, ana dili o dil olan kişiler tarafından gözden geçirilmedi. Dili Ayarlar'dan değiştirebilirsin.

Source: `lib/app/app_translation_catalog.dart:12-26` (14 tags: tr, en, es-419, pt-BR, de, fr, ja, ar, it, ko, id, pl, hi, zh-Hans), `lib/app/screens/settings_screen.dart:117-118,282-340` (language selector). Review state: no native reader is recorded for the twelve languages; the in-app note and its record are not on this main, so no pointer.

## 12. How do I sign in, change language, or sign out?

**EN.** Sign-in is with an e-mail address and a password. Sign-up, password reset and "resend e-mail" use the same e-mail. Open Settings, then the account button, to sign in, sign out, change your password or delete your account. The language is changed separately in Settings, and "system language" is one of the choices. When you sign out, the app asks whether this account's data stays on this phone or is removed. If you keep it, it opens again when you sign in to the same account. If you remove it, practice history cannot be brought back; your account and your membership stay. Data of other accounts, practice done without an account and phone settings are not touched.

**TR.** Giriş e-posta adresi ve parola iledir. Kayıt, parola sıfırlama ve e-postayı yeniden gönderme aynı e-postayı kullanır. Giriş yapmak, çıkış yapmak, parolanı değiştirmek ya da hesabını silmek için Ayarlar'ı, sonra hesap düğmesini aç. Dil Ayarlar'da ayrıca değiştirilir; "sistem dili" seçeneklerden biridir. Çıkış yaparken uygulama bu hesabın verilerinin telefonda kalmasını mı, kaldırılmasını mı istediğini sorar. Saklarsan aynı hesaba yeniden giriş yaptığında açılır. Kaldırırsan çalışma geçmişi geri getirilemez; hesabın ve üyeliğin kalır. Diğer hesapların verilerine, hesapsız yapılan çalışmalara ve telefon ayarlarına dokunulmaz.

Source: `core:motion_account_client.dart:483-509` (sign-up), `:513` (`signInWithPassword`), `:525` (reset), `:536` (resend), `:552` (password change), `:558` (`signOut`); no other sign-in method is called in `core:motion_account_client.dart` (searched `signInWith`: only `:513`). Settings account button: `lib/app/screens/settings_screen.dart:135-138`. Language selector with "system": `:282-300` (`_system = 'system'`). Choice at sign-out (O2-060): `lib/app/account_removal/`.

## 13. How do I delete my account?

**EN.** In the app: Settings, account, "Delete Yula Lab account". The dialog says: "This deletes your shared account and access in all five apps, then erases local history in this app. Cancel any store subscription separately in your Apple or Google account." It also says other Yula Lab apps and devices remove this account's history the next time they open online. Afterwards the app shows a receipt with the date, what was deleted, what stays on the phone and a receipt number. The app does not save it: copy it if you want to keep it. A deleted account cannot be brought back. If you cannot use the app, the deletion section of the privacy page explains how to ask for deletion: https://yulalab.com/privacy/motion#motion-account-deletion. How long deletion takes is not stated here.

**TR.** Uygulamada: Ayarlar, hesap, "Yula Lab hesabını sil". Pencere şunu söyler: "Ortak hesabın ve beş uygulamadaki üyelik hakların silinir. Ardından bu uygulamadaki yerel geçmiş temizlenir. Mağaza aboneliğini Apple veya Google hesabından ayrıca iptal etmelisin." Ayrıca diğer Yula Lab uygulamaları ve cihazlar bu hesabın geçmişini bir sonraki çevrimiçi açılışlarında siler. Ardından uygulama tarihi, nelerin silindiğini, telefonda nelerin kaldığını ve bir makbuz numarasını gösteren bir makbuz açar. Uygulama makbuzu saklamaz; saklamak istersen kopyala. Silinen hesap geri getirilemez. Uygulamayı kullanamıyorsan gizlilik sayfasının silme bölümü silme talebinin nasıl yapılacağını anlatır: https://yulalab.com/privacy/motion#motion-account-deletion. Silmenin ne kadar sürdüğü burada belirtilmez.

Source: `core:motion_account_page.dart:755-790` (dialog), `core:motion_account_localizations.dart:925-927,1557-1559,2102-2104` (texts), `core:motion_account_client.dart:572-640` (`deleteCommonAccount`: function `motion-delete-account`, local cleanup after the server confirms). Receipt (O2-060): `lib/app/account_removal/removal_receipt.dart`; its number is the start of the SHA-256 of the account id, which the server keeps in `motion_deleted_account_receipts`. Web path: `docs/store/account-data-safety-draft.md:190-208` (read of the public page on 2026-10-15, anchor `motion-account-deletion`); the live page content today: not verified. What the server removes beyond what the dialog says: the edge function is not in this repo, not verified. Duration: not stated in code or docs, not verified.

## 14. Who can use the app? Is there an age limit?

**EN.** Yula Lab accounts are for people aged 13 or older. If a sign-up declares an age under 13, the account is not opened, and the app keeps a marker on that device so entering another age on the same device does not reopen sign-up.

**TR.** Yula Lab hesapları 13 yaş ve üzeri içindir. Kayıtta 13 yaşından küçük bir yaş bildirilirse hesap açılmaz; uygulama o cihazda bir işaret tutar, bu yüzden aynı cihazda başka bir yaş girmek kaydı yeniden açmaz.

Source: `core:motion_age_policy.dart:7-8,114` (`minimumAge = 13`), `lib/app/age_gate_store.dart:7-9,40-43` (marker `ostinato.age_gate.v1.json`), `lib/app/motion_account_bootstrap.dart:236-249` (under-13 stays the permanent block while `ostinatoParentalConsentEnabled` is false, `lib/app/ostinato_release_policy.dart:118`). Not written on purpose: the rules for ages between 13 and a country's consent age.

## 15. Where is my progress kept? What happens on a new phone? Does it work offline?

**EN.** Your lesson results, streak and weekly goal are kept in files on this device. This version does not sync them to an account. On a new phone, or after you delete and reinstall the app, the app does not bring that progress back by itself. Your membership is tied to your account, so signing in and restoring purchases brings the membership back; the lesson progress is not part of it. In Settings you can copy your lesson results, self-checks and test parts as text (JSON) to keep a copy; this version cannot load that copy back. In Settings you can also reset your lesson progress. Offline: the microphone analysis and the lesson progress files do not use the network in the code. A membership answer already received is kept on the device for up to seven days without a connection, so paid lessons can open offline within that time. Signing in, restoring a purchase and deleting an account need a connection.

**TR.** Ders sonuçların, serin ve haftalık hedefin bu cihazdaki dosyalarda tutulur. Bu sürüm onları hesaba eşitlemez. Yeni bir telefonda ya da uygulamayı silip yeniden kurduktan sonra uygulama bu ilerlemeyi kendiliğinden geri getirmez. Üyeliğin hesabına bağlıdır; giriş yapıp satın alımları geri yüklemek üyeliği geri getirir, ders ilerlemesi buna dahil değildir. Ayarlar'dan ders sonuçlarını, öz denetimlerini ve test bölümlerini metin (JSON) olarak kopyalayıp saklayabilirsin; bu sürüm kopyayı geri yükleyemez. Ayarlar'dan ders ilerlemeni de sıfırlayabilirsin. Çevrimdışı: mikrofon analizi ve ilerleme dosyaları kodda ağı kullanmaz. Alınmış bir üyelik cevabı cihazda bağlantısız en fazla yedi gün tutulur; ücretli dersler bu süre içinde çevrimdışı açılabilir. Giriş yapmak, satın alımı geri yüklemek ve hesabı silmek bağlantı ister.

Source: `lib/app/screens/v1_home_copy.dart:37-40` (progress stays on this device, no sync), `lib/app/ostinato_release_policy.dart:46` (`ostinatoProgressSyncAvailable = false`), `lib/app/practice/loop/practice_progress_store.dart:11-14,259-283` (local per-account file, "No audio, no network"), `lib/app/screens/settings_screen.dart` (`ProgressResetSettingCard`, reset), `lib/app/progress_export.dart` and `lib/app/screens/progress_export_card.dart` (copy as text), `lib/app/membership_record_store.dart:6-12` (seven days). The tuner's own network use was not checked, so the public answer does not mention it: not verified. OS backup and restore of app files on a new phone: not verified (`docs/store/PRIVACY-DECLARATIONS-2.0.md:143`); the public answer says only that the app does not do it.

## 16. What is the tuner?

**EN.** The tuner is a free tool on the home screen. It has guitar, bass and ukulele presets and listens through the microphone: in Auto mode you play an open string and it guesses which one, in Manual mode you pick the string, and in Chromatic mode it shows the nearest note of any sound.

**TR.** Akort aleti ana ekrandaki ücretsiz bir araçtır. Gitar, bas ve ukulele ayarları vardır ve mikrofonla dinler: Otomatik modda açık bir teli çalarsın ve hangisi olduğunu tahmin eder, Elle modda teli sen seçersin, Kromatik modda herhangi bir sesin en yakın notasını gösterir.

Source: `lib/app/screens/library_screen.dart:219-225` (entry), `lib/app/tuner/tuner_copy.dart:6` (title "Tuner"/"Akort"), `lib/app/tuner/tuner_screen.dart:49`, modes `lib/app/tuner/tuner_copy.dart:7-9,27-40`. The "listen, try, fix" repeat loop and the ghost screen are closed (`lib/app/ostinato_release_policy.dart:46`, `:60`) and are not described.

## 17. How do I reach support or report a problem?

**EN.** Write to support@yulalab.com. The support page is https://yulalab.com/en/support; it lists the address for support and feedback. Include the product (Ostinato), the app version and the step where you got stuck. Do not send passwords, verification codes or private records. The app has no feedback form inside it.

**TR.** support@yulalab.com adresine yaz. Destek sayfası https://yulalab.com/en/support; destek ve geri bildirim için adresi orada bulursun. Ürünü (Ostinato), uygulama sürümünü ve takıldığın adımı yaz. Parola, doğrulama kodu ya da özel kayıt gönderme. Uygulamanın içinde geri bildirim formu yoktur.

Source: `docs/store/listing.json:56` (`supportUrl`), support page of the website repo `src/app/[locale]/support/page.tsx:47,62` (address and advice text; read only). No feedback form in `lib/app/screens/settings_screen.dart` (rows read: `:100-250`): not exhaustively searched.

## 18. Does the app send crash reports?

**EN.** No. The app sends no crash reports. No analytics tool is built into the app.

**TR.** Hayır. Uygulama kilitlenme raporu göndermez. Uygulamaya yerleşik bir analiz aracı yoktur.

Source: `lib/app/crash_report/crash_report_release.dart` (while `ostinatoCrashReportSenderConfigured` is false: consent always "no", sender sends nothing, endpoint is an empty `Uri()`); no analytics package: `docs/store/PRIVACY-DECLARATIONS-2.0.md:31` (row 16, search list); the four usage events (`ostinatoUsageEventsAvailable`, false) are not in a release build, change this answer before they open. The app does call the account backend (sign-in, membership, deletion) and the stores; the answer is about crash and usage data only.

---

## Not answered here

- Prices and the price in your country: the store page shows the price for the user's country. Send the user to the App Store or Google Play page.
- Refund requests and their result: the store decides. The membership page has a "Request a refund in the store" button that opens the store's refund page (`lib/app/membership_copy.dart:12-24`, `lib/app/ostinato_membership_page.dart:44-48`). Send the user there.
- Billing problems, charges, family sharing and Ask to Buy: the store's own support (Apple or Google).
- Free trial or introductory offers: depend on the store and the account; the offer is shown on the membership page. Send the user to the membership page and the store.
- When a feature, course or language will be open: not answered; the repo states no dates.
- A lost password or an e-mail that does not arrive: use "forgot password" and "resend e-mail" in the account page (`core:motion_account_client.dart:525,536`); if that fails, support.
- Whether a particular device is supported: not verified in the repo; the store page lists the requirements.
- How long account deletion takes and what the provider keeps in its logs: not stated in the repo (`docs/store/PRIVACY-DECLARATIONS-2.0.md:34`); send the user to the privacy page and support.
