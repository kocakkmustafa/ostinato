# Ostinato support FAQ (source text)

This file is the source text for the public Ostinato support page of Yula Lab. The website team publishes it; the website is built in another repository.

- Languages: English and Turkish are written here. The other 12 app languages are not written in this file.
- Checked against: `main` `74e8b70d`, app version `2.0.0+13` (`pubspec.yaml#version`), as a release build (switches in `lib/app/ostinato_release_policy.dart`). The shared account code (repository `motion-core`, read at `81ce82bf`; the names were found again on 2027-01-01 at `2f66ab63`; nothing of it changed up to the pin in `pubspec.yaml#motion_account`) is written below as `core:`; the paths after `core:` are inside `packages/motion_account/lib/src/`.
- The `Source:` lines under each answer are for maintainers. They are not part of the public page. Do not publish them. A pointer is written `path#name`: the declaration, key or heading to look for, not a line number; `#name` alone is in the file named before it.
- Rule: an answer is changed in the same pull request as the behaviour it describes, here and in the 12 translations `FAQ.<language>.md` beside this file. `test/o2_122_support_answers_test.dart` compares their numbers, lists, addresses and button names with this file; a change of the other words needs a reader.
- Lesson numbers are not written here on purpose: the count lives in `tool/count_lessons.py` and a gate watches README and store text.

---

## How to open Settings (shown above the questions)

**EN.** To open Settings, tap "Setup" on the main screen, then "Settings".

**TR.** Ayarlar'ı açmak için ana ekranda "Kurulum"a, sonra "Ayarlar"a dokun.

Source: `lib/app/stage/stage_copy.dart#handleSetup`, `#settings`, `lib/app/stage/device_layer.dart#_DeviceLayerState.build`. If the answers are ever shown one by one, repeat this line in answers 5, 9, 12, 13 and 17.

## 1. What is Ostinato, and which instruments and courses are open?

**EN.** Ostinato is a music practice app by Yula Lab. The microphone listens to the notes you play or sing and the rhythms you clap, and the app shows what it heard. In singing it can measure only some notes; where it cannot, the screen says so and you mark the note yourself. In this version the guitar course, the ear training course, the voice course and the piano course are open. The singing and humming tasks of the voice course are for people aged 18 or older. Its reading, listening, rhythm and quiz lessons are for every age. The tuner is open too. Each course page shows how many lessons the course has.

**TR.** Ostinato, Yula Lab'ın müzik pratiği uygulamasıdır. Mikrofon çaldığın ya da söylediğin notaları ve alkışladığın ritimleri dinler, uygulama ne duyduğunu gösterir. Şarkı söylerken notaların yalnızca bir kısmını ölçebilir; ölçemediği yerde ekran bunu söyler ve notayı sen işaretlersin. Bu sürümde gitar kursu, kulak eğitimi kursu, ses (vokal) kursu ve piyano kursu açıktır. Ses kursunun söyleme ve mırıldanma görevleri 18 yaş ve üzeri içindir. Bu kursun okuma, dinleme, ritim ve soru dersleri her yaş içindir. Akort aleti de açıktır. Her kursun sayfası, kursta kaç ders olduğunu gösterir.

Source: `lib/app/ostinato_release_policy.dart#ostinatoOpenInstruments` (`ostinatoOpenInstruments = {'guitar', 'voice', 'piano'}`), `#ostinatoVoiceAvailable` (voice open), `#ostinatoPianoAvailable` (piano open), `#ostinatoEarTrainingOpen` (ear training open), `lib/app/screens/library_screen.dart#LibraryScreen.build` and `lib/app/stage/other_practice_layer.dart#OtherPracticeLayer.build` (tuner entries), `lib/app/screens/v1_home_copy.dart#micBodyVoice` (what the microphone listens to), `lib/app/voice/voice_judge.dart#voiceProven` and `lib/app/voice/voice_copy.dart#measuresSome` (only some sung notes are measured), `lib/app/voice/voice_rules.dart#kVoiceMinimumAge` (18 for singing and humming). Lesson count on the course page: `lib/app/practice/loop/v1_course_copy.dart#earIntro` to `#intro`, shown at `lib/app/practice/loop/v1_practice_list_screen.dart#_V1PracticeListScreenState.build`.

## 2. Is Ostinato on the App Store and Google Play?

**EN.** Ostinato is offered in the App Store. Your phone's store page shows whether it is offered for your device and country.

**TR.** Ostinato App Store'da sunulur. Cihazında ve ülkende sunulup sunulmadığını telefonunun mağaza sayfası gösterir.

Source: `docs/store/listing.json#$status` (`$status`) and `#$urlWhy` (`$urlWhy`: the live App Store record read back on 2026-12-03, version 1.0.2). The stores were not read again for this check. Google Play listing state and whether 2.0 is public: not verified.

## 4. What is free, and what needs a membership?

**EN.** Level 1 of the guitar course, of the ear training course, of the voice course and of the piano course is free. Later levels need a membership. The tuner is free. You can use the free lessons and the tuner without an account. You need an account to start or restore a membership. The membership is tied to your account, so it works on every device where you sign in.

**TR.** Gitar kursunun, kulak eğitimi kursunun, ses (vokal) kursunun ve piyano kursunun 1. seviyesi ücretsizdir. Sonraki seviyeler üyelik ister. Akort aleti ücretsizdir. Ücretsiz dersleri ve akort aletini hesapsız kullanabilirsin. Üyelik başlatmak ya da geri yüklemek için hesap gerekir. Üyelik hesabına bağlıdır, bu yüzden giriş yaptığın her cihazda geçerlidir.

Source: `lib/app/course_access.dart#ostinatoV1FreeStages` (free stage `s1` per course), `#isFreeV1Lesson` (a lesson outside the free stages is paid), `#admitV1Lesson` (free lessons open without a membership question), `lib/app/screens/library_screen.dart#LibraryScreen.build` (tuner is free), `lib/app/membership_copy.dart#signInFirst` (membership tied to the account). Practice without an account: `lib/app/practice/loop/practice_progress_store.dart#V1PracticeProgressStore` keeps a local record when there is no account id. A signed-out user is admitted as a guest: `core:motion_identity_gate.dart#_synchronize`.

## 5. How do I restore a purchase?

**EN.** Open Settings, tap "Membership", then tap "Restore purchases". If you are not signed in, the app first asks you to sign in or create an account. Use the account that should have the membership. The app then looks for your purchases and checks them. If the membership does not appear, tap "Refresh status". If you deleted the account you bought the membership with, the app may ask you to tap "Restore purchases" to use the store subscription with the account you are signed in to now.

**TR.** Ayarlar'ı aç, "Üyelik"e dokun, sonra "Satın almaları geri yükle"ye dokun. Giriş yapmadıysan uygulama önce giriş yapmanı ya da hesap oluşturmanı ister. Üyeliğin olmasını istediğin hesabı kullan. Uygulama sonra satın almalarını arar ve doğrular. Üyelik görünmüyorsa "Durumu yenile"ye dokun. Üyeliği satın aldığın hesabı sildiysen uygulama, mağaza aboneliğini şu an giriş yaptığın hesapta kullanmak için "Satın almaları geri yükle"ye dokunmanı isteyebilir.

Source: `lib/app/ostinato_membership_page.dart#_restore` (`_restore`), `#_signInFromPage` (sign-in first), `#_OstinatoMembershipPageState.build` (the two buttons), `#_OstinatoMembershipPageState.build` (`restoreRequired` shown), `lib/app/membership_copy.dart#restoreRequired` (`restoreRequired`, server answer 409 `purchase_restore_required`). Texts from Core: `core:motion_account_localizations.dart#restorePurchases` (button), `#refreshStatus` (refresh), `#lookingForPurchases`, `#foundPurchases`, `#restoreFailed` (looking, found, failed). What the server does with a restored purchase: edge function not in this repo, not verified.

## 6. How do I cancel my subscription?

**EN.** The store manages subscriptions, not the app. On the membership page, tap "Manage subscription in the store". This opens the subscription page of the App Store or Google Play, where you can cancel. Deleting your account does not cancel a store subscription. Cancel it in the store as well.

**TR.** Abonelikleri uygulama değil mağaza yönetir. Üyelik sayfasında "Mağazada aboneliği yönet"e dokun. App Store'un ya da Google Play'in abonelik sayfası açılır, iptali orada yapabilirsin. Hesabını silmek mağaza aboneliğini iptal etmez. Onu mağazada ayrıca iptal et.

Source: `lib/app/ostinato_membership_page.dart#storeSubscriptionsUri` (store subscription URLs by platform), `#_OstinatoMembershipPageState.build` (button; label `core:motion_account_localizations.dart#manageInStore`); account deletion text `core:motion_account_localizations.dart#deleteExplanation` and `lib/app/account_removal/account_removal_copy.dart#deletedSubscription`.

## 7. The app says my purchase is linked to another account

**EN.** The message is: "This purchase is linked to another account. To use it, sign in with the account you bought it with." It means that the store purchase is linked to a different Yula Lab account. Sign in with that account to use the membership. The message does not move the membership to another account.

**TR.** Mesaj şöyle: "Bu abonelik başka bir hesaba bağlı. Kullanmak için satın aldığın hesapla giriş yap." Bu, mağazadaki satın almanın başka bir Yula Lab hesabına bağlı olduğu anlamına gelir. Üyeliği kullanmak için o hesapla giriş yap. Bu mesaj üyeliği başka bir hesaba taşımaz.

Source: `lib/app/membership_copy.dart#accountConflict` (ticket OST-189, server answer 409 `purchase_account_conflict`), shown at `lib/app/ostinato_membership_page.dart#_OstinatoMembershipPageState.build`, set at `#_handleOutcome`. How the server links a purchase to an account: edge function not in this repo, not verified; the answer keeps to what the message says.

## 8. Is my audio sent anywhere? When does the app use the microphone?

**EN.** The app asks for microphone permission the first time something is measured: in setup, in the tuner or in a lesson. While you practise, the microphone listens to the notes you play or sing and the rhythms you clap. In Settings the app says: "Audio is processed on this device and is not uploaded".

The singing tasks are not recorded. What you play is not recorded unless you turn on "Listen to my own recording" in Settings. It is off by default. When it is on, the app keeps up to three minutes of a practice run as a temporary, unencrypted audio file on this device, so you can listen to it. If a run is interrupted and you continue it, the app keeps only what you play from then on. The app does not upload this file. It deletes the file when you start the next run, when a run fails or is abandoned, when you leave the lesson, and when the app goes to the background. If the app closes unexpectedly, it deletes the file the next time it opens.

The app closes the microphone when you stop, leave the screen, change account or move the app to the background. If your phone's microphone indicator stays on after that, close the app. Without microphone permission you can still read the lessons and use the self-checks.

**TR.** Uygulama mikrofon iznini, bir şey ilk kez ölçüldüğünde ister: kurulumda, akort aletinde ya da bir derste. Pratik yaparken mikrofon çaldığın ya da söylediğin notaları ve alkışladığın ritimleri dinler. Uygulama Ayarlar'da şunu söyler: "Ses bu cihazda işlenir ve yüklenmez".

Söyleme görevleri kaydedilmez. Ayarlar'da "Kendi kaydımı dinle"yi açmadıkça çaldığın kaydedilmez. Bu seçenek varsayılan olarak kapalıdır. Açıkken uygulama, dinleyebilmen için bir pratik turunun en fazla üç dakikasını bu cihazda geçici ve şifresiz bir ses dosyası olarak tutar. Bir tur yarıda durur ve sonra devam edersen, uygulama yalnız devam ettikten sonra çaldığını tutar. Uygulama bu dosyayı yüklemez. Sonraki tura başladığında, bir tur hata verdiğinde ya da yarıda kaldığında, dersten çıktığında ve uygulama arka plana geçtiğinde dosyayı siler. Uygulama beklenmedik biçimde kapanırsa dosyayı bir sonraki açılışta siler.

Durdurduğunda, ekrandan çıktığında, hesap değiştirdiğinde ya da uygulamayı arka plana aldığında uygulama mikrofonu kapatır. Bundan sonra telefonunun mikrofon göstergesi açık kalırsa uygulamayı kapat. Mikrofon izni olmadan da dersleri okuyabilir ve öz-kontrolleri kullanabilirsin.

Source: `lib/app/screens/settings_copy.dart#micBodyVoice` and `lib/app/screens/v1_home_copy.dart#micBodyVoice` (the app's own wording while the voice course is open), `lib/app/voice/voice_session.dart` (nothing of a singing task is recorded), `ios/Runner/Info.plist#NSMicrophoneUsageDescription` (iOS permission text), `lib/app/audio/mic_permission_gate.dart#_status`, `#startAfterPermission` (permission request), `lib/app/practice/own_recording/own_recording.dart#OwnRecorder` (temporary WAV, deletion points), `#maxSeconds` (180 seconds), a pause drops the take and "Continue" begins a new one `lib/app/practice/loop/practice_session_controller.dart#pauseForBackground`, `#resumeAfterBackground`, sweep at launch `lib/main.dart#sweepOwnRecordingOnLaunch`, `lib/app/practice/own_recording/own_recording_copy.dart#settingTitle` to `#settingBody` (setting text), `lib/app/practice/own_recording/own_recording_preference.dart#read` (off by default), `lib/app/screens/settings_screen.dart#SettingsScreen.build`, `#OwnRecordingSettingCard` (the switch). The "closure could not be confirmed" texts belong to one screen only: `lib/app/screens/guitar_note_observation_screen.dart#_message`. Limits of the proof, from `docs/store/PRIVACY-DECLARATIONS-2.0.md` (table 1, row 13): the test `test/ost_p0_02_egress_test.dart` finds no network call in the audio and practice sources and none while a fake microphone runs, but it does not cover native code, isolates or plugins, and no on-device capture was done. That is why the answer quotes the app for the general statement about audio; keep it as a quote.

## 9. The app did not hear me

**EN.** Open Settings and tap "Microphone health". It shows whether microphone access is on and what usually helps. You can try these:

- If microphone access is off, allow it in the phone's Settings.
- On iPhone, Voice Isolation can filter out your instrument. Set Mic Mode to Standard in Control Center.
- If a headset microphone is in use, unplug the headset or turn off Bluetooth. The phone's own microphone hears you better.
- Bring the phone closer to where you play, and make sure nothing covers the microphone. If the sound distorts, move the phone a little away.
- If the app's own sound reaches the microphone, lower the app volume or use headphones.
- If the room is noisy, move somewhere quieter.
- Play fast or close notes one by one.

The setup measures the sound delay separately for the speaker, wired headphones and Bluetooth.

**TR.** Ayarlar'ı aç ve "Mikrofon sağlığı"na dokun. Mikrofon erişiminin açık olup olmadığını ve genellikle neyin işe yaradığını gösterir. Şunları deneyebilirsin:

- Mikrofon erişimi kapalıysa telefonun Ayarlar'ından izin ver.
- iPhone'da Ses İzolasyonu enstrümanını süzebilir. Denetim Merkezi'nde Mikrofon Modu'nu Standart yap.
- Kulaklık mikrofonu kullanılıyorsa kulaklığı çıkar ya da Bluetooth'u kapat. Telefonun kendi mikrofonu seni daha iyi duyar.
- Telefonu çaldığın yere yaklaştır ve mikrofonun üstünü bir şeyin örtmediğinden emin ol. Ses bozuluyorsa telefonu biraz uzaklaştır.
- Uygulamanın kendi sesi mikrofona giriyorsa uygulama sesini kıs ya da kulaklık tak.
- Ortam gürültülüyse daha sessiz bir yere geç.
- Hızlı ya da birbirine yakın notaları tek tek çal.

Kurulum, ses gecikmesini hoparlör, kablolu kulaklık ve Bluetooth için ayrı ölçer.

Source: `lib/app/screens/settings_screen.dart#SettingsScreen.build` (button to `MicrophoneHealthScreen`), `lib/app/practice/setup/mic_health_copy.dart#title` to `#tipsHeading`, `lib/app/practice/setup/mic_health_screen.dart#_MicrophoneHealthScreenState.build` (Mic Mode tip on iOS only), hints in `lib/app/practice/loop/hearing_hint_copy.dart#permission` to `#general`, `lib/app/practice/setup/setup_wizard_screen.dart#setupWarningText` (setup warnings), `lib/app/practice/setup/latency_calibration.dart#CalibrationRoute` (three routes).

## 10. What do the camera lessons do? Is the camera needed?

**EN.** The camera is optional, and every lesson can be done without it. In a few guitar lessons it works as a mirror for your hands. In the sitting lesson it can give a hint when your upper body leans away from how you first sat. The app asks for permission when you start the camera in such a lesson. The image is processed on your phone; Ostinato never saves it and never sends it. When the camera part of the sitting lesson runs to its end, a short summary is saved on your phone and is not synced: the date, the length, how many readings were taken and how many of them showed a lean. In Settings, "Delete camera summaries" removes them; "Reset lesson progress" removes them too. If you said no to the permission, tick the checklist instead; you can change the permission in the phone's settings.

**TR.** Kamera isteğe bağlıdır; her ders kamerasız da yapılabilir. Birkaç gitar dersinde ellerin için ayna olur. Oturuş dersinde, gövden ilk oturuşuna göre eğildiğinde ipucu verebilir. Uygulama izni, böyle bir derste kamerayı başlattığında ister. Görüntü telefonunda işlenir; Ostinato onu asla kaydetmez, asla göndermez. Oturuş dersinin kamera bölümü sonuna kadar çalışınca kısa bir özet telefonuna kaydedilir ve eşitlenmez: tarihi, süresi, kaç okuma yapıldığı ve bunların kaçında eğilme görüldüğü. Ayarlar'daki "Kamera özetlerini sil" bunları siler; "Ders ilerlemesini sıfırla" da siler. İzin vermediysen kontrol listesini işaretlemen yeterlidir; izni telefonun ayarlarından değiştirebilirsin.

Source: `lib/app/screens/v1_home_copy.dart` (`cameraBody`), `lib/app/screens/settings_copy.dart` (`cameraBody`, `cameraDelete`, `progressResetBody`), `lib/app/practice/camera/camera_lesson.dart` (the seven lessons), `lib/app/session_store.dart` (the summary), `ios/Runner/Info.plist` (`NSCameraUsageDescription`). That the image is never saved or sent was read in our code and in the native camera code (2026-12-23) and is guarded by `test/o2_078_camera_image_promise_test.dart`; no network capture was made on a phone. The answer speaks of the image only. The summary is a local file and no code sends it.

## 11. Which languages does Ostinato have?

**EN.** Ostinato has 14 languages. English and Turkish are the source languages. The translations into the other twelve languages have not been reviewed by native speakers. If a sentence is unclear, the English text is the reference. You can change the language in Settings.

**TR.** Ostinato 14 dilde sunulur. İngilizce ve Türkçe kaynak dillerdir. Diğer on iki dilin çevirileri, ana dili o dil olan kişiler tarafından gözden geçirilmedi. Bir cümle anlaşılmazsa İngilizce metin esas alınır. Dili Ayarlar'dan değiştirebilirsin.

Source: `lib/app/app_translation_catalog.dart#supportedLanguageTags` (14 tags: tr, en, es-419, pt-BR, de, fr, ja, ar, it, ko, id, pl, hi, zh-Hans), `lib/app/screens/settings_screen.dart#SettingsScreen.build`, `#_LanguageSettings` (language selector). Review state: `lib/app/translation_review.dart#translationReviewStates`, in-app note `lib/app/screens/translation_review_note.dart#TranslationReviewNote.build`, record `docs/l10n/NATIVE-REVIEW-EXCEPTION.md`.

## 12. How do I sign in, change language, or sign out?

**EN.** Open Settings and tap "Account". You sign in with an e-mail address and a password. If you forgot your password or want to change it, go to the sign-in page, enter your e-mail address and tap "Forgot password". If you are signed in, sign out first. Then open the link in the e-mail right away.

To change the language, open Settings and choose it under the language setting. "Use device language" is one of the choices.

When you sign out, the app asks what to do with this account's data on the phone. If you choose "Sign out and keep my data", it opens again when you sign in to the same account. If you choose "Sign out and remove my data", the app removes this account's lesson results, practice history, goals and choices from the phone and cannot bring them back. Your account and your membership stay. Language and sound setup, practice done without an account and the data of other accounts also stay on the phone.

**TR.** Ayarlar'ı aç ve "Hesap"a dokun. E-posta adresi ve şifreyle giriş yaparsın. Şifreni unuttuysan ya da değiştirmek istiyorsan giriş sayfasına git, e-posta adresini yaz ve "Şifremi unuttum"a dokun. Giriş yapmış durumdaysan önce çıkış yap. Sonra e-postadaki bağlantıyı hemen aç.

Dili değiştirmek için Ayarlar'ı aç ve dil ayarından seç. "Cihaz dilini kullan" seçeneklerden biridir.

Çıkış yaparken uygulama, bu hesabın telefondaki verilerine ne yapılacağını sorar. "Çıkış yap ve verilerimi sakla"yı seçersen veriler aynı hesaba yeniden giriş yaptığında açılır. "Çıkış yap ve verilerimi kaldır"ı seçersen uygulama bu hesabın ders sonuçlarını, çalışma geçmişini, hedeflerini ve tercihlerini telefondan kaldırır ve geri getiremez. Hesabın ve üyeliğin kalır. Dil ve ses kurulumu, hesapsız yapılan çalışmalar ve diğer hesapların verileri de telefonda kalır.

Source: `lib/app/screens/settings_screen.dart#SettingsScreen.build` (account button), `#_LanguageSettings` (language selector, device language). Sign-in form with "Forgot password" and, on the create-account form, "Resend verification email": `core:motion_account_page.dart#_signInForm`; the signed-in page has no password change: `#_profile`. Client calls: `core:motion_account_client.dart#signUp`, `#signUpWithAge` (sign-up), `#signIn` (`signInWithPassword`, the only sign-in method called), `#sendPasswordReset` (reset), `#resendConfirmation` (resend), `#updatePassword` (new password after the e-mail link), `#signOut` (`signOut`). A password can be changed only shortly after sign-in: `lib/app/account_removal/account_removal_copy.dart#recentBody`. Choice at sign-out (O2-060): `lib/app/account_removal/account_removal_copy.dart#askTitle` to `#keepData`, what is removed and what stays `#removedWhat` to `#stays`, `lib/app/ownership_guarded_account_client.dart#signOut`.

## 13. How do I delete my account?

**EN.** In the app, open Settings, tap "Account", then "Delete Yula Lab account". The app shows this text: "This deletes your Yula Lab account and your access in every Yula Lab app that uses it, then erases local history in this app. Cancel any store subscription separately in your Apple or Google account." Other Yula Lab apps and devices remove this account's history the next time they open online. To confirm, enter your password and tap "Delete account".

Then the app shows a receipt. It has the date, what was deleted, what stays on the phone and a receipt number. The app does not save the receipt. Tap "Copy receipt" if you want to keep it. Language and sound setup, practice done without an account and the data of other accounts stay on the phone. A deleted account cannot be brought back.

If you cannot use the app, the privacy page explains how to ask for deletion: https://yulalab.com/en/privacy/motion#motion-account-deletion. We do not state here how long deletion takes.

**TR.** Uygulamada Ayarlar'ı aç, "Hesap"a, sonra "Yula Lab hesabını sil"e dokun. Uygulama şu metni gösterir: "Bu işlem Yula Lab hesabını ve bu hesabı kullanan tüm Yula Lab uygulamalarındaki erişimini siler, ardından bu uygulamadaki yerel geçmişi temizler. Mağaza aboneliğini Apple veya Google hesabından ayrıca iptal etmelisin." Diğer Yula Lab uygulamaları ve cihazlar, bu hesabın geçmişini bir sonraki çevrimiçi açılışlarında siler. Onaylamak için şifreni gir ve "Hesabı sil"e dokun.

Sonra uygulama bir makbuz gösterir. Makbuzda tarih, nelerin silindiği, telefonda nelerin kaldığı ve bir makbuz numarası vardır. Uygulama makbuzu saklamaz. Saklamak istersen "Makbuzu kopyala"ya dokun. Dil ve ses kurulumu, hesapsız yapılan çalışmalar ve diğer hesapların verileri telefonda kalır. Silinen hesap geri getirilemez.

Uygulamayı kullanamıyorsan gizlilik sayfası silme talebinin nasıl yapılacağını anlatır: https://yulalab.com/privacy/motion#motion-account-deletion. Silmenin ne kadar sürdüğünü burada belirtmiyoruz.

Source: `core:motion_account_page.dart#_confirmDeletion`, `core:motion_delete_dialog.dart#MotionDeleteAccountDialog` (dialog with the password), `core:motion_account_client.dart#confirmPassword` (check before the deletion), `core:motion_account_localizations.dart#deleteMotionAccount`, `#deleteExplanation`, `#confirmDeleteAccount`, `#deleteOtherDevices` (texts), `core:motion_account_client.dart#deleteCommonAccount` (`deleteCommonAccount`: local cleanup after the server confirms). Receipt (O2-060): `lib/app/account_removal/removal_receipt.dart#deletionReceiptNumber`, `lib/app/account_removal/removal_receipt_view.dart#removalReceiptLines`, `#_ReceiptState.build`, texts `lib/app/account_removal/account_removal_copy.dart#date` to `#copyFailed`. If some files could not be removed, the receipt says so and the app removes them at the next opening online. The under-13 marker of answer 14 is a device file and also stays (`lib/app/account_root_files.dart#eraseDeviceRootPersonalFiles`). Web path: `docs/store/account-data-safety-draft.md#2026-10-15 herkese açık silme yönergesi okuması` (read of the public page on 2026-10-15); the live page content today: not verified. What the server removes beyond what the dialog says: the edge function is not in this repo, not verified. Duration: not stated in code or docs, not verified.

## 14. Who can use the app? Is there an age limit?

**EN.** Yula Lab accounts are for people 13 and older. When you create an account, the app asks for your birth month and year, not the day. If they show an age under 13, the account is not created. The app then keeps a marker on that device, so entering another age does not open sign-up again. Singing and humming tasks in ear training are for people aged 18 or over. If your account does not tell the app your age, it asks "Are you 18 or older?" and keeps only yes or no on this device. Without a yes you do these lessons on the screen, without singing.

**TR.** Yula Lab hesapları 13 yaş ve üzeri içindir. Hesap oluştururken uygulama doğduğun ayı ve yılı sorar, günü sormaz. Bunlar 13 yaşından küçük olduğunu gösterirse hesap oluşturulmaz. Uygulama o cihazda bir işaret tutar, bu yüzden başka bir yaş girmek kaydı yeniden açmaz. Kulak eğitimindeki söyleme ve mırıldanma görevleri 18 yaş ve üzeri içindir. Hesabın uygulamaya yaşını bildirmiyorsa uygulama “18 yaşında ya da daha büyük müsün?” diye sorar ve bu cihazda yalnızca evet ya da hayır bilgisini saklar. Evet demediysen bu dersleri ekranda, söylemeden yaparsın.

Source: `core:motion_age_policy.dart#minimumAge` (`minimumAge = 13`), `core:motion_account_localizations.dart#ageIntro`, `#ageBlocked` (texts), `lib/app/age_gate_store.dart#AgeGateStore`, `#markBlocked` (marker), `lib/app/motion_account_bootstrap.dart#underAgeBlocked`, `#accountPage` (under-13 stays blocked: the parent path is closed in every build, O2-091). Not written on purpose: the rules for ages between 13 and a country's consent age.

## 15. Where is my progress kept? What happens on a new phone? Does it work offline?

**EN.** The app keeps your lesson results, streak and weekly goal in files on this device. This version does not sync them to your account. If your phone makes its own backup, that backup may contain a copy of these files. The app does not control that backup, and removing data in the app does not remove it from a backup.

On a new phone, or after you delete and reinstall the app, the app does not bring your progress back by itself. We have not tested moving progress with a phone backup. Your membership is tied to your account: sign in and, if needed, restore your purchases.

With "Copy progress" in Settings you can copy your lesson results, self-checks and test parts as text (JSON). The copy does not include your streak or weekly goal. This version cannot load the copy back into the app. "Reset progress" in Settings removes your lesson progress, self-checks, passed test parts, ear-training weak points, the bar waiting to be played again, the camera summaries of the sitting lesson and the comfortable pitch, the speaking pitch, the range and the age answer saved for the voice course from this device. The measured pitch of your piano is deleted too. If singing is closed, for example for a rest, the reset does not open it earlier. Your streak and weekly goal stay. A reset cannot be undone.

Without an account, you can open the app and practise the free lessons offline. If you are signed in, the app also opens offline, as long as it could check your account on this phone within the last seven days. After that it needs a connection when it starts; without one it offers "Retry" and "Continue as guest". Continuing as a guest signs you out on this phone. That account's progress stays on the phone and opens again when you sign in. If the connection drops while the app is open, your lesson goes on and you stay signed in. Paid lessons can stay open for a while too. Do not count on paid lessons offline. If "Continue as guest" does nothing the first time, tap it again. Signing in, restoring a purchase and deleting an account need a connection.

**TR.** Uygulama ders sonuçlarını, serini ve haftalık hedefini bu cihazdaki dosyalarda tutar. Bu sürüm onları hesabına eşitlemez. Telefonun kendi yedeğini alıyorsa bu yedekte dosyaların bir kopyası bulunabilir. Uygulama o yedeği yönetmez; uygulamada veri kaldırmak onu yedekten kaldırmaz.

Yeni bir telefonda ya da uygulamayı silip yeniden kurduktan sonra uygulama ilerlemeni kendiliğinden geri getirmez. İlerlemeyi telefon yedeğiyle taşımayı denemedik. Üyeliğin hesabına bağlıdır: giriş yap ve gerekirse satın almalarını geri yükle.

Ayarlar'daki "İlerlemeyi kopyala" ile ders sonuçlarını, öz-kontrollerini ve test bölümlerini metin (JSON) olarak kopyalayabilirsin. Kopyada serin ve haftalık hedefin yoktur. Bu sürüm kopyayı uygulamaya geri yükleyemez. Ayarlar'daki "İlerlemeyi sıfırla" ders ilerlemeni, öz-kontrollerini, geçtiğin test bölümlerini, kulak eğitimindeki zayıf noktalarını, yeniden çalınmayı bekleyen ölçüyü, oturuş dersinin kamera özetlerini ve ses kursu için kaydedilen rahat perdeni, konuşma perdeni, ses aralığını ve yaş yanıtını bu cihazdan siler. Piyanonun ölçülen perdesi de silinir. Söyleme şu an kapalıysa, örneğin dinlenme için, sıfırlama onu daha erken açmaz. Serin ve haftalık hedefin kalır. Sıfırlama geri alınamaz.

Hesapsız kullanıyorsan uygulamayı çevrimdışı açıp ücretsiz derslere çalışabilirsin. Giriş yaptıysan ve uygulama son yedi gün içinde bu telefonda hesabını doğrulayabildiyse çevrimdışı da açılır. Daha uzun süre geçtiyse açılırken bağlantı ister; bağlantı yoksa "Yeniden dene" ve "Misafir olarak devam et" seçeneklerini sunar. Misafir olarak devam etmek bu telefonda hesabından çıkış yapar. O hesabın ilerlemesi telefonda kalır ve giriş yaptığında yeniden açılır. Uygulama açıkken bağlantı kesilirse dersin sürer ve hesabın açık kalır. Ücretli dersler de bir süre açık kalabilir. Ücretli derslere çevrimdışıyken güvenme. "Misafir olarak devam et" ilk dokunuşta işe yaramazsa bir kez daha dokun. Giriş yapmak, satın almayı geri yüklemek ve hesabı silmek bağlantı ister.

Source: `V1HomeCopy.progressBody` in `lib/app/screens/v1_home_copy.dart` (saved on this device and perhaps in its backup, signing in copies nothing), `lib/app/ostinato_release_policy.dart#ostinatoProgressSyncAvailable` (`ostinatoProgressSyncAvailable = false`; on the day it opens, rewrite the statements on syncing, a new phone or reinstall, what signing in brings back, and offline use), `lib/app/practice/loop/practice_progress_store.dart#V1PracticeProgressStore` and `lib/app/retention/weekly_goal_store.dart#WeeklyGoalStore` (local files per account). Phone backup: the Android rules exclude only the session and preference files, `encrypted_takes/`, the camera summaries and `device_only/` (setup results, last confirmed account, copies of damaged files) (`android/app/src/main/res/xml/backup_rules.xml`, `data_extraction_rules.xml`), iOS only these two folders (`ios/Runner/AppDelegate.swift`); the lesson results, streak and weekly goal can be in a backup (`docs/store/PRIVACY-DECLARATIONS-2.0.md` ("Not verified")); a restore from a backup: not verified. Copy: `lib/app/screens/settings_copy.dart#progressCopyTitle` to `#progressCopyButton`, `lib/app/progress_export.dart#ProgressExport`. Reset: `lib/app/screens/settings_copy.dart#progressResetTitle` to `#progressResetConfirm`, `lib/app/screens/settings_screen.dart#ProgressResetSettingCard`. Start without a connection: a stored session opens the app when the server confirms it, or for seven days after the last confirmation on this phone (`core:motion_last_confirmation.dart#motionOfflineStartLimit`, `lib/app/membership_record_store.dart#OstinatoLastConfirmationStore`; test `test/o2_116_offline_start_test.dart`); the two buttons `core:motion_identity_gate.dart#_blocker`; guest keeps the account's files `core:motion_account_runtime.dart#continueAsGuest`. Read in code, not tried on a device. Seven days: `core:motion_account_client.dart#motionMembershipOfflineGrace`, `#_askServer`, `lib/app/membership_record_store.dart#OstinatoMembershipRecordStore`, `lib/app/motion_account_bootstrap.dart#paidAccessFromRemembered`; the answer is forgotten at sign-out. The answer does not promise paid lessons for seven days: they need a membership answer from the last seven days too. A running lesson goes on when the session cannot be renewed offline (`core:motion_account_runtime.dart#_staysOpen`; `lib/app/account_ownership_epoch.dart`, the handler of stream errors; test `test/o2_116_lesson_offline_test.dart`). Not tried on a phone.

## 16. What is the tuner?

**EN.** The tuner is a free tool. On the main screen, open "Another practice" and tap "Tuner". Then tap "Start with permission" and keep the strings silent for a moment. It listens through the phone's own microphone. It has these presets:

- Guitar: Standard, Drop D, Half step down, DADGAD, Open G
- Bass: 4-string, 5-string
- Ukulele: Standard (high G), Low G

It has three modes. In Auto you play any open string and the tuner guesses which one. In Manual you pick the string first. In Chromatic it shows the nearest note of any sound.

**TR.** Akort aleti ücretsiz bir araçtır. Ana ekranda "Başka çalış"ı aç ve "Akort"a dokun. Sonra "İzinle başlat"a dokun ve telleri bir an sessiz tut. Telefonun kendi mikrofonuyla dinler. Şu hazır ayarları vardır:

- Gitar: Standart, Drop D, Yarım ses aşağı, DADGAD, Open G
- Bas: 4 telli, 5 telli
- Ukulele: Standart (yüksek Sol), Alçak Sol

Üç modu vardır. Otomatik modda herhangi bir açık teli çalarsın, akort aleti hangisi olduğunu tahmin eder. Elle modunda önce teli seçersin. Kromatik modda her sesin en yakın notasını gösterir.

Source: `lib/app/stage/other_practice_layer.dart#OtherPracticeLayer.build` and `lib/app/screens/library_screen.dart#LibraryScreen.build` (entries), `lib/app/tuner/tunings.dart#TuningPresets` (presets), `lib/app/tuner/tuner_copy.dart#title` (title), `#presetStandard` to `#presetUkuleleLowG` (preset names), `#modeAuto` to `#modeChromaticHint` (modes), `#start` (start button), `#phaseUnsupported` (own microphone). The "listen, try, fix" repeat loop is closed (`lib/app/ostinato_release_policy.dart#ostinatoListenTryFixRepeatOpen`) and is not described.

## 17. How do I reach support or report a problem?

**EN.** Write to support@yulalab.com. In the app, you can open Settings and tap "Help and feedback". It opens the support page in your browser: https://yulalab.com/en/support. In your message, write the product (Ostinato) and the step where you got stuck. Add the app version: it stands at the end of Settings. Do not send passwords, verification codes or private records. There is no feedback form inside the app.

**TR.** support@yulalab.com adresine yaz. Uygulamada Ayarlar'ı açıp "Yardım ve geri bildirim"e de dokunabilirsin. Destek sayfası tarayıcında açılır: https://yulalab.com/support. Mesajında ürünü (Ostinato) ve takıldığın adımı yaz. Uygulama sürümünü de ekle: Ayarlar'ın sonunda yazar. Şifre, doğrulama kodu ya da özel kayıt gönderme. Uygulamanın içinde geri bildirim formu yoktur.

Source: `lib/app/legal_pages.dart#supportPageUri` (each of the 14 languages opens its own page), `lib/app/screens/settings_help_row.dart#_SettingsHelpRowState.build` (button), `lib/app/screens/settings_screen.dart#SettingsScreen.build`, `docs/store/listing.json#supportUrl` (`supportUrl`), support page of the website repo `src/app/[locale]/support/page.tsx` (address and advice text; read only). The live page: answers in all 14 languages (read 2026-12-26).

## 18. Does the app send crash reports?

**EN.** No. The app does not send crash reports or usage events. It contains no analytics tool. Your phone may share crash data with Apple or Google through its own system setting. The app does not control that.

**TR.** Hayır. Uygulama kilitlenme raporu ya da kullanım olayı göndermez. İçinde bir analiz aracı yoktur. Telefonun, kendi sistem ayarı üzerinden kilitlenme verisini Apple ya da Google ile paylaşabilir. Uygulama bunu yönetmez.

Source: `lib/app/ostinato_release_policy.dart#ostinatoCrashReportSenderConfigured` (`ostinatoCrashReportSenderConfigured = false`), `lib/app/crash_report/crash_report_release.dart#buildReleaseCrashReporter` (while false: consent always "no", the sender sends nothing), `lib/main.dart#crashConsent`; `lib/app/ostinato_release_policy.dart#ostinatoUsageEventsAvailable` and `lib/main.dart#startOstinato` (usage events are closed and not in a release build); no analytics package: `docs/store/PRIVACY-DECLARATIONS-2.0.md` (table 1, row 16, search list). Change this answer before either switch opens. The app does call the account backend (sign-in, membership, deletion) and the stores; the answer is about crash and usage data only.

---

## Not answered here

- Prices and the price in your country: the store page shows the price for the user's country. Send the user to the App Store or Google Play page.
- Refund requests and their result: the store decides. The membership page has a "Request a refund in the store" ("Mağazada iade iste") button that opens the store's refund page (`lib/app/membership_copy.dart#refundGuide` to `#refundLink`, `lib/app/ostinato_membership_page.dart#storeRefundUri`, `#_OstinatoMembershipPageState.build`). Send the user there.
- Billing problems, charges, family sharing and Ask to Buy: the store's own support (Apple or Google).
- Free trial or introductory offers: depend on the store and the account; the offer is shown on the membership page. Send the user to the membership page and the store.
- When a feature, course or language will be open: not answered; the repo states no dates.
- A lost password or an e-mail that does not arrive: "Forgot password" is on the sign-in page and in the account deletion dialog, "Resend verification email" is on the create-account page (`core:motion_account_page.dart#_signInForm`); if that fails, support.
- Whether a particular device is supported: not verified in the repo; the store page lists the requirements.
- How long account deletion takes and what the provider keeps in its logs: not stated in the repo (`docs/store/PRIVACY-DECLARATIONS-2.0.md`, table 1 row 19 and checklist line 19); send the user to the privacy page and support.
