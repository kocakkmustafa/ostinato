import '../drill/drill_copy.dart';
import '../ui_copy.dart';

/// O2-158 texts of the voice drills. The situations and answers follow
/// `rust/src/drill/voice/situations.rs`, where each answer has its source; no
/// teacher, singer or doctor checked them, and no text may say otherwise.
/// Mirrored in `content/ui/voice-drill.json`.
abstract final class VoiceDrillCopy {
  static const UiCopy banner = (
    'This lesson has questions on the screen. You do not sing in this part.',
    'Bu derste ekranda sorular var. Bu bölümde söylemezsin.',
  );
  static const UiCopy drillFirst = (
    'Pass the questions on the screen first.',
    'Önce ekrandaki soruları geç.',
  );
  static const UiCopy unavailable = (
    'The questions could not be opened. Go back and try again.',
    'Sorular açılamadı. Geri dön ve yeniden dene.',
  );
  static const UiCopy situation = (
    'Which answer fits best?',
    'En iyi uyan cevap hangisi?',
  );
  static const UiCopy breathSpot = (
    'Look at the mark ‸ in the line. Breathe there, or keep singing?',
    'Satırdaki ‸ işaretine bak. Orada nefes mi alırsın, söylemeye devam mı edersin?',
  );
  static const UiCopy higherNote = (
    'Listen. Which note is higher? Ignore how loud it is.',
    'Dinle. Hangi nota daha tiz? Ne kadar gür olduğuna bakma.',
  );
  static const UiCopy intervalSeen = (
    'Go from degree {v0} to degree {v1}. What is it?',
    '{v0}. dereceden {v1}. dereceye git. Bu nedir?',
  );
  static const UiCopy intervalHeard = (
    'Listen to the two notes. What is it?',
    'İki notayı dinle. Bu nedir?',
  );
  static const UiCopy majorOrMinor = (
    'Listen. Is it major or minor?',
    'Dinle. Majör mü, minör mü?',
  );
  static const UiCopy relativeMinor = (
    'The chords set {v0} major. Which note is home in the minor key that shares its notes?',
    'Akorlar {v0} majörü kuruyor. Onunla aynı notaları kullanan minör tonda ev hangi nota?',
  );
  static const UiCopy relativeMajor = (
    'The chords set {v0} minor. Which note is home in the major key that shares its notes?',
    'Akorlar {v0} minörü kuruyor. Onunla aynı notaları kullanan majör tonda ev hangi nota?',
  );
  static const UiCopy syllable = (
    'Which syllable belongs to degree {v0}?',
    '{v0}. derecenin hecesi hangisi?',
  );
  static const UiCopy mapPhraseEnd = (
    'Listen to the melody. In which bar does phrase {v0} end?',
    'Ezgiyi dinle. {v0}. cümle hangi ölçüde biter?',
  );
  static const UiCopy mapBreath = (
    'Where is the breath point of phrase {v0}? At the end of which bar?',
    '{v0}. cümlenin nefes noktası nerede? Hangi ölçünün sonunda?',
  );
  static const UiCopy mapRepeated = (
    'Which phrases have the same notes?',
    'Hangi cümlelerin notaları aynı?',
  );
  static const UiCopy mapNew = (
    'Which phrase brings new notes?',
    'Hangi cümle yeni notalar getiriyor?',
  );
  static const UiCopy mapLowest = (
    'Which phrase goes lowest?',
    'Hangi cümle en pese iniyor?',
  );
  static const UiCopy barOption = ('Bar {v0}', '{v0}. ölçü');
  static const UiCopy phraseOption = ('Phrase {v0}', '{v0}. cümle');
  static const UiCopy bluesOrder = (
    'Tap the three lines of the 12-bar blues in order.',
    '12 ölçülük blues’un üç satırına sırayla dokun.',
  );
  static const UiCopy tapEveryDo = (
    'C major: tap every do. The numbers count the notes from left to right.',
    'Do majör: her do’ya dokun. Sayılar notaları soldan sağa sayar.',
  );
  static const UiCopy noteNumber = ('Note {v0}', '{v0}. nota');
  static const UiCopy score = (
    '{v0} of {v1} correct. Passing needs {v2}.',
    '{v1} sorudan {v0} doğru. Geçmek için {v2} gerekir.',
  );
  static const UiCopy passed = (
    'You passed the questions.',
    'Soruları geçtin.',
  );
  static const UiCopy lessCareful = (
    'Here the answer was less careful than the right one. Read the right answers, then take a new set:',
    'Burada cevap, doğru cevaptan daha az dikkatliydi. Doğru cevapları oku, sonra yeni bir set yap:',
  );

  static const UiCopy _speakingVoiceEasy = (
    'Your speaking voice feels easy.',
    'Konuşma sesin rahat.',
  );
  static const UiCopy _mouthALittleDry = (
    'Your mouth is a little dry. Your voice feels easy.',
    'Ağzın biraz kuru. Sesin rahat.',
  );
  static const UiCopy _voiceTiredAfterLongTalking = (
    'Your voice is tired after a lot of talking.',
    'Çok konuştuktan sonra sesin yorgun.',
  );
  static const UiCopy _hoarseOrIllToday = (
    'You are hoarse or ill today.',
    'Bugün sesin kısık ya da hastasın.',
  );
  static const UiCopy _painOrBurning = (
    'You feel pain or burning while you sing.',
    'Söylerken ağrı ya da yanma hissediyorsun.',
  );
  static const UiCopy _dizzy = ('You feel dizzy.', 'Başın dönüyor.');
  static const UiCopy _effortKeepsGrowing = (
    'Singing takes more and more effort. Nothing hurts.',
    'Söylemek gittikçe daha çok çaba istiyor. Ağrı yok.',
  );
  static const UiCopy _highNoteNeedsPushing = (
    'A high note only comes when you push.',
    'Tiz bir nota yalnız zorladığında geliyor.',
  );
  static const UiCopy _mouthDryVoiceEasy = (
    'Your mouth is dry. Your voice feels easy.',
    'Ağzın kuru. Sesin rahat.',
  );
  static const UiCopy _urgeToClearThroat = (
    'You feel like clearing your throat.',
    'Boğazını temizleme isteği duyuyorsun.',
  );
  static const UiCopy _longBlockWithoutABreak = (
    'You have sung a long block without a break. Your voice feels easy.',
    'Mola vermeden uzun bir blok söyledin. Sesin rahat.',
  );
  static const UiCopy _voiceTiredAfterLoudEvening = (
    'Your voice is tired after a loud evening.',
    'Gürültülü bir akşamdan sonra sesin yorgun.',
  );
  static const UiCopy _afterLongNoteAtPhraseEnd = (
    'After a long note at the end of a phrase',
    'Cümle sonundaki uzun notadan sonra',
  );
  static const UiCopy _afterFinalNoteBeforeNewPhrase = (
    'After the last note, before a new phrase',
    'Son notadan sonra, yeni cümleden önce',
  );
  static const UiCopy _middleOfAWord = (
    'In the middle of a word',
    'Bir sözcüğün ortasında',
  );
  static const UiCopy _insideARunOfShortNotes = (
    'Inside a run of short notes',
    'Art arda gelen kısa notaların içinde',
  );
  static const UiCopy _betweenTwoTiedNotes = (
    'Between two tied notes',
    'Bağla birleşen iki nota arasında',
  );
  static const UiCopy _afterACommaInTheWords = (
    'After a comma in the words',
    'Sözlerdeki virgülden sonra',
  );
  static const UiCopy _beforeTheLastNoteOfAPhrase = (
    'Right before the last note of a phrase',
    'Cümlenin son notasından hemen önce',
  );
  static const UiCopy _feelsLikeSpeakingVoice = (
    'The sound feels like your speaking voice.',
    'Ses, konuşma sesin gibi geliyor.',
  );
  static const UiCopy _lightHighSound = (
    'The sound feels lighter and higher.',
    'Ses daha hafif ve daha tiz geliyor.',
  );
  static const UiCopy _fewNotesWhereTheVoiceFlips = (
    'There are a few notes where the voice suddenly flips. What are they called?',
    'Birkaç notada ses birden değişiyor. Bu notaların adı ne?',
  );
  static const UiCopy _voiceCracksOnASlide = (
    'Your voice cracks on a slide. What do you do next?',
    'Kaydırırken sesin çatlıyor. Sonra ne yaparsın?',
  );
  static const UiCopy _topNoteFeelsTight = (
    'The top note feels tight. What do you do next?',
    'En tiz nota sıkışık geliyor. Sonra ne yaparsın?',
  );
  static const UiCopy _colourChangesSuddenlyOnTheWayUp = (
    'On the way up the colour of the voice changes suddenly. Where are you?',
    'Yukarı çıkarken sesin rengi birden değişiyor. Neredesin?',
  );
  static const UiCopy _longTalkingDayBeforePractice = (
    'You talked a lot today. Your voice is not tired, and you want to practise.',
    'Bugün çok konuştun. Sesin yorgun değil ve çalışmak istiyorsun.',
  );
  static const UiCopy _voiceTiredAfterRegisterWork = (
    'Your voice is tired after register work.',
    'Register çalışmasından sonra sesin yorgun.',
  );
  static const UiCopy _softerAndLighterNearTheTop = (
    'You sing softer and lighter near the top.',
    'Tepeye yakın daha yumuşak ve daha hafif söylüyorsun.',
  );
  static const UiCopy _skipOrChangeOctaveWhenTight = (
    'A note feels tight, so you leave it out or change the octave.',
    'Bir nota sıkışık geliyor; onu atlıyor ya da oktavını değiştiriyorsun.',
  );
  static const UiCopy _stopAtFirstTightNote = (
    'You end the exercise at the first tight note.',
    'Alıştırmayı ilk sıkışan notada bitiriyorsun.',
  );
  static const UiCopy _shortRegularSessions = (
    'You practise in short, regular sessions.',
    'Kısa ve düzenli oturumlarla çalışıyorsun.',
  );
  static const UiCopy _warmUpBeforeRangeWork = (
    'You warm up before range work.',
    'Menzil çalışmasından önce ısınıyorsun.',
  );
  static const UiCopy _pushLouderToReachANote = (
    'You push louder to reach a note.',
    'Bir notaya ulaşmak için sesini daha gür çıkarıp zorluyorsun.',
  );
  static const UiCopy _liftChinForHighNote = (
    'You lift your chin to reach a high note.',
    'Tiz bir notaya ulaşmak için çeneni kaldırıyorsun.',
  );
  static const UiCopy _pressDownForLowNote = (
    'You press down to reach a low note.',
    'Pes bir notaya ulaşmak için aşağı bastırıyorsun.',
  );
  static const UiCopy _beatLastWeeksTopNote = (
    'You try to beat last week’s top note.',
    'Geçen haftanın en tiz notasını geçmeye çalışıyorsun.',
  );
  static const UiCopy _keepGoingThroughScratchyThroat = (
    'Your throat feels scratchy and you keep going.',
    'Boğazın gıcıklanıyor ve devam ediyorsun.',
  );
  static const UiCopy _oneNotePerSyllable = (
    'Each syllable gets one note.',
    'Her heceye bir nota düşüyor.',
  );
  static const UiCopy _severalNotesOnOneVowel = (
    'One vowel carries several notes.',
    'Tek bir ünlü birkaç nota taşıyor.',
  );
  static const UiCopy _quickStepwiseNotesOnOneSyllable = (
    'Quick notes move by step on one syllable.',
    'Hızlı notalar tek hecede basamakla ilerliyor.',
  );
  static const UiCopy _threeNotesAroundOneNote = (
    'A short figure of three notes goes around a note.',
    'Üç notalık kısa bir figür bir notanın çevresinde dolaşıyor.',
  );
  static const UiCopy _entersTheNoteFromJustBelow = (
    'The voice enters the note from just below.',
    'Ses notaya hemen altından giriyor.',
  );
  static const UiCopy _pitchDropsAtTheEndOfTheNote = (
    'The pitch drops at the end of the note.',
    'Notanın sonunda perde aşağı iniyor.',
  );
  static const UiCopy _veryShortNoteBeforeTheMainNote = (
    'A very short note comes just before the main one.',
    'Asıl notadan hemen önce çok kısa bir nota geliyor.',
  );
  static const UiCopy _newPieceNeverHeard = (
    'The piece is new. You have never heard it.',
    'Parça yeni. Onu hiç duymadın.',
  );
  static const UiCopy _phrasesKnownNoBreathMarks = (
    'You know where the phrases are. No breath is marked.',
    'Cümlelerin yerini biliyorsun. Hiçbir nefes yeri işaretli değil.',
  );
  static const UiCopy _onePhraseKeepsSlipping = (
    'One phrase keeps slipping.',
    'Bir cümle hep kayıyor.',
  );
  static const UiCopy _notesSecureOnLa = (
    'The notes feel secure on “la”.',
    'Notalar “la” ile sağlam.',
  );
  static const UiCopy _joinsBetweenPhrasesBreak = (
    'The join between two phrases keeps breaking. '
        'The breath points are marked, but the end of the first phrase is not secure.',
    'İki cümlenin birleştiği yer hep kopuyor. '
        'Nefes noktaları işaretli, ama ilk cümlenin sonu sağlam değil.',
  );

  /// The situations of `situations.rs`, by their key.
  static const Map<String, UiCopy> situations = {
    'speaking_voice_easy': _speakingVoiceEasy,
    'mouth_a_little_dry': _mouthALittleDry,
    'voice_tired_after_long_talking': _voiceTiredAfterLongTalking,
    'hoarse_or_ill_today': _hoarseOrIllToday,
    'pain_or_burning': _painOrBurning,
    'dizzy': _dizzy,
    'effort_keeps_growing': _effortKeepsGrowing,
    'high_note_needs_pushing': _highNoteNeedsPushing,
    'mouth_dry_voice_easy': _mouthDryVoiceEasy,
    'urge_to_clear_throat': _urgeToClearThroat,
    'long_block_without_a_break': _longBlockWithoutABreak,
    'voice_tired_after_loud_evening': _voiceTiredAfterLoudEvening,
    'after_long_note_at_phrase_end': _afterLongNoteAtPhraseEnd,
    'after_final_note_before_new_phrase': _afterFinalNoteBeforeNewPhrase,
    'middle_of_a_word': _middleOfAWord,
    'inside_a_run_of_short_notes': _insideARunOfShortNotes,
    'between_two_tied_notes': _betweenTwoTiedNotes,
    'after_a_comma_in_the_words': _afterACommaInTheWords,
    'before_the_last_note_of_a_phrase': _beforeTheLastNoteOfAPhrase,
    'feels_like_speaking_voice': _feelsLikeSpeakingVoice,
    'light_high_sound': _lightHighSound,
    'few_notes_where_the_voice_flips': _fewNotesWhereTheVoiceFlips,
    'voice_cracks_on_a_slide': _voiceCracksOnASlide,
    'top_note_feels_tight': _topNoteFeelsTight,
    'colour_changes_suddenly_on_the_way_up': _colourChangesSuddenlyOnTheWayUp,
    'long_talking_day_before_practice': _longTalkingDayBeforePractice,
    'voice_tired_after_register_work': _voiceTiredAfterRegisterWork,
    'softer_and_lighter_near_the_top': _softerAndLighterNearTheTop,
    'skip_or_change_octave_when_tight': _skipOrChangeOctaveWhenTight,
    'stop_at_first_tight_note': _stopAtFirstTightNote,
    'short_regular_sessions': _shortRegularSessions,
    'warm_up_before_range_work': _warmUpBeforeRangeWork,
    'push_louder_to_reach_a_note': _pushLouderToReachANote,
    'lift_chin_for_high_note': _liftChinForHighNote,
    'press_down_for_low_note': _pressDownForLowNote,
    'beat_last_weeks_top_note': _beatLastWeeksTopNote,
    'keep_going_through_scratchy_throat': _keepGoingThroughScratchyThroat,
    'one_note_per_syllable': _oneNotePerSyllable,
    'several_notes_on_one_vowel': _severalNotesOnOneVowel,
    'quick_stepwise_notes_on_one_syllable': _quickStepwiseNotesOnOneSyllable,
    'three_notes_around_one_note': _threeNotesAroundOneNote,
    'enters_the_note_from_just_below': _entersTheNoteFromJustBelow,
    'pitch_drops_at_the_end_of_the_note': _pitchDropsAtTheEndOfTheNote,
    'very_short_note_before_the_main_note': _veryShortNoteBeforeTheMainNote,
    'new_piece_never_heard': _newPieceNeverHeard,
    'phrases_known_no_breath_marks': _phrasesKnownNoBreathMarks,
    'one_phrase_keeps_slipping': _onePhraseKeepsSlipping,
    'notes_secure_on_la': _notesSecureOnLa,
    'joins_between_phrases_break': _joinsBetweenPhrasesBreak,
  };

  static const UiCopy _singOn = ('Sing on', 'Söylemeye devam et');
  static const UiCopy _pauseAndRest = ('Pause and rest', 'Ara ver ve dinlen');
  static const UiCopy _stopForToday = ('Stop for today', 'Bugünlük dur');
  static const UiCopy _sipAndGoOn = (
    'Sip water and go on',
    'Bir yudum su iç ve devam et',
  );
  static const UiCopy _quietBreak = ('Take a quiet break', 'Sessiz mola ver');
  static const UiCopy _endForToday = ('End for today', 'Bugünlük bitir');
  static const UiCopy _shorterLighterSession = (
    'Plan a shorter, lighter session',
    'Daha kısa ve hafif bir oturum planla',
  );
  static const UiCopy _breatheHere = ('Breathe here', 'Burada nefes al');
  static const UiCopy _keepSinging = ('Keep singing', 'Söylemeye devam et');
  static const UiCopy _chestVoice = ('Chest voice', 'Göğüs sesi');
  static const UiCopy _headVoice = ('Head voice', 'Kafa sesi');
  static const UiCopy _breakArea = ('The break', 'Geçiş bölgesi');
  static const UiCopy _lighterAndSlower = (
    'Sing lighter and slower',
    'Daha hafif ve daha yavaş söyle',
  );
  static const UiCopy _louderAndHarder = (
    'Sing louder and harder',
    'Daha gür ve daha sert söyle',
  );
  static const UiCopy _turnBackOrSkip = (
    'Turn back or leave the note out',
    'Geri dön ya da notayı atla',
  );
  static const UiCopy _safeRangeWork = (
    'Safe range work',
    'Güvenli menzil çalışması',
  );
  static const UiCopy _forcing = ('Forcing', 'Zorlama');
  static const UiCopy _syllabic = ('Syllabic singing', 'Hecesel söyleyiş');
  static const UiCopy _melisma = ('Melisma', 'Melisma');
  static const UiCopy _run = ('Run', 'Koşu');
  static const UiCopy _turn = ('Turn', 'Dönüş');
  static const UiCopy _scoop = ('Scoop', 'Scoop');
  static const UiCopy _fallOff = ('Fall-off', 'Düşüş');
  static const UiCopy _graceNote = ('Grace note', 'Süs notası');
  static const UiCopy _mapThePiece = (
    'Map the piece',
    'Parçanın haritasını çıkar',
  );
  static const UiCopy _markBreathPoints = (
    'Mark the breath points',
    'Nefes noktalarını işaretle',
  );
  static const UiCopy _onePhraseSlowly = (
    'Practise one phrase slowly',
    'Tek cümleyi yavaş çalış',
  );
  static const UiCopy _addTheWords = ('Add the words', 'Sözleri ekle');
  static const UiCopy _restNow = ('Rest for today', 'Bugünlük dinlen');
  static const UiCopy _firstNote = ('The first note', 'Birinci nota');
  static const UiCopy _secondNote = ('The second note', 'İkinci nota');
  static const UiCopy _step = ('A step', 'Basamak');
  static const UiCopy _skip = ('A skip', 'Atlama');

  static const Map<String, UiCopy> options = {
    'sing_on': _singOn,
    'pause_and_rest': _pauseAndRest,
    'stop_for_today': _stopForToday,
    'sip_and_go_on': _sipAndGoOn,
    'quiet_break': _quietBreak,
    'end_for_today': _endForToday,
    'shorter_lighter_session': _shorterLighterSession,
    'breathe_here': _breatheHere,
    'keep_singing': _keepSinging,
    'chest_voice': _chestVoice,
    'head_voice': _headVoice,
    'break_area': _breakArea,
    'lighter_and_slower': _lighterAndSlower,
    'louder_and_harder': _louderAndHarder,
    'turn_back_or_skip': _turnBackOrSkip,
    'safe_range_work': _safeRangeWork,
    'forcing': _forcing,
    'syllabic': _syllabic,
    'melisma': _melisma,
    'run': _run,
    'turn': _turn,
    'scoop': _scoop,
    'fall_off': _fallOff,
    'grace_note': _graceNote,
    'map_the_piece': _mapThePiece,
    'mark_breath_points': _markBreathPoints,
    'one_phrase_slowly': _onePhraseSlowly,
    'add_the_words': _addTheWords,
    'rest_now': _restNow,
    'first_note': _firstNote,
    'second_note': _secondNote,
    'step': _step,
    'skip': _skip,
    'same': DrillCopy.same,
    'different': DrillCopy.different,
    'interval_number_2': DrillCopy.number2,
    'interval_number_3': DrillCopy.number3,
    'interval_number_4': DrillCopy.number4,
    'interval_number_5': DrillCopy.number5,
    'interval_number_8': DrillCopy.number8,
    'M2': DrillCopy.major2,
    'M3': DrillCopy.major3,
    'P5': DrillCopy.perfect5,
    'major': DrillCopy.qualityMajor,
    'minor': DrillCopy.qualityMinor,
  };

  static final List<UiCopy> all = [
    banner,
    drillFirst,
    unavailable,
    situation,
    breathSpot,
    higherNote,
    intervalSeen,
    intervalHeard,
    majorOrMinor,
    relativeMinor,
    relativeMajor,
    syllable,
    mapPhraseEnd,
    mapBreath,
    mapRepeated,
    mapNew,
    mapLowest,
    barOption,
    phraseOption,
    bluesOrder,
    tapEveryDo,
    noteNumber,
    score,
    passed,
    lessCareful,
    ...situations.values,
    for (final o in options.values)
      if (!DrillCopy.all.contains(o)) o,
  ];
}
