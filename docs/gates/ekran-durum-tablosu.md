# Ekran × durum tablosu (YENİ-32)

Makine okunur kaynak: `ekran-durum-tablosu.v1.json`; kapı: `tools/test_screen_state_table.py` (aday kümesi `test/generated/screen_candidates.json`, `tools/gen_screen_candidates.py`; üyelik kanıtı `test/reachable_screens_test.dart`).

Hücre: `dosya:satır` (durumun çizildiği yer) · `YOK — gerekçe` · `EKSİK — ne`. Çevrimdışı: yalnız üyelik ekranı ağa çıkar; diğerleri salt yerel (ücretli derste ölçü tekrarının başlatma denetimi sahneden gelir).

Tanım: **menü derinliği** = kök yüzeyden ayar/gezinme menüsüyle ulaşılan (`kök`/`menü`) ekranların kökten adım sayısı; tavan 3. **Görev akışı derinliği** = bir derse/akışa girdikten sonraki adımlar (`akış`: kurulum kontrolü → canlı → gözden geçirme, sonuç, kamera/ayna, test akışı); gerçek derinlik yazılır, tavan yok, bilgi olarak raporlanır. Derinlik elle yazılmaz: `yol`dan türetilir (kapı yazılı değeri sınar). Akış ekranının yolu `akışBaşlangıçları` (Lesson, Reader, Practice) ekranından geçmeli; üst ekranın derinliği +1 olmalı.

| Ekran | Tür | Menü derinliği | Görev akışı derinliği | Yol |
|---|---|---|---|---|
| OnboardingScreen | kök | 0 | - | Onboarding |
| LibraryScreen | menü | 1 | - | StageHome > Library |
| PieceLibraryScreen | menü | 1 | - | StageHome > Pieces |
| PieceScreen | menü | 2 | - | StageHome > Pieces > Piece |
| StageHomeScreen | kök | 0 | - | StageHome |
| StageIntroScreen | kök | 0 | - | StageIntro |
| FirstThreeMinutesScreen | kök | 0 | - | FirstThreeMinutes |
| SettingsScreen | menü | 1 | - | StageHome > Settings |
| MicrophoneHealthScreen | menü | 2 | - | StageHome > Settings > Mic health |
| MidiKeyboardScreen | menü | 2 | - | StageHome > Settings > Music keyboard |
| TunerScreen | menü | 1 | - | StageHome > Tuner |
| InstrumentScreenRoute | menü | 1 | - | StageHome > Instrument |
| CourseScreenRoute | menü | 2 | - | StageHome > Instrument > Course |
| LessonScoredScreenRoute | menü | 2 | - | StageHome > Library > Lesson |
| LessonDemoScreenRoute | menü | 3 | - | StageHome > Instrument > Course > Lesson |
| LessonLockedScreenRoute | menü | 3 | - | StageHome > Instrument > Course > Lesson |
| V1PracticeListScreen | menü | 1 | - | StageHome > list |
| V1LessonReaderScreen | menü | 2 | - | StageHome > list > Reader |
| DrillScreen | menü | 3 | - | StageHome > list > Reader > Drill |
| VoiceTaskScreen | menü | 3 | - | StageHome > list > Reader > Voice screen |
| VoicePartsScreen | menü | 3 | - | StageHome > list > Reader > Voice parts |
| VoiceDrillScreen | menü | 3 | - | StageHome > list > Reader > Voice questions |
| PianoTaskScreen | menü | 3 | - | StageHome > list > Reader > Piano line |
| PianoTuningScreen | menü | 3 | - | StageHome > list > Reader > Piano tuning |
| GuitarNoteObservationScreen | menü | 2 | - | StageHome > Instrument > Note observation |
| SetupWizardScreen | menü | 1 | - | StageHome > Setup |
| PracticeLoopScreen | menü | 2 | - | StageHome > list > Practice |
| NextDayRepeatScreen | menü | 1 | - | StageHome > Bar again |
| RepeatRunScreen | menü | 2 | - | StageHome > Bar again > Bar run |
| OstinatoMembershipPage | menü | 2 | - | StageHome > Settings > Membership |
| FamilyPlanScreen | menü | 3 | - | StageHome > Settings > Membership > Family plan |
| CancelHelpScreen | menü | 3 | - | StageHome > Settings > Membership > Help |
| ReviewScreenRoute | akış | - | 4 | StageHome > list > Reader > Camera hold > Review |
| PracticeResultScreen | akış | - | 3 | StageHome > list > Practice > Result |
| SoundCheckScreen | akış | - | 3 | StageHome > list > Practice > Sound check |
| CameraHoldScreen | akış | - | 3 | StageHome > list > Reader > Camera hold |
| MirrorHoldScreen | akış | - | 3 | StageHome > list > Reader > Mirror hold |
| TestFlowScreen | akış | - | 3 | StageHome > ear course > Reader > Test flow |
| SelfCheckPart | akış | - | 4 | StageHome > ear course > Reader > Test flow > Self-check |

Durum hücreleri için JSON dosyasına bakın (37 ekran × 4 durum).
