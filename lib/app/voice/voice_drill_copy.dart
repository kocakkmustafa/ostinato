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

  /// The situations of `situations.rs`, by their key.
  static const Map<String, UiCopy> situations = {
    'speaking_voice_easy': (
      'Your speaking voice feels easy.',
      'Konuşma sesin rahat.',
    ),
    'mouth_a_little_dry': (
      'Your mouth is a little dry. Your voice feels easy.',
      'Ağzın biraz kuru. Sesin rahat.',
    ),
    'voice_tired_after_long_talking': (
      'Your voice is tired after a lot of talking.',
      'Çok konuştuktan sonra sesin yorgun.',
    ),
    'hoarse_or_ill_today': (
      'You are hoarse or ill today.',
      'Bugün sesin kısık ya da hastasın.',
    ),
    'pain_or_burning': (
      'You feel pain or burning while you sing.',
      'Söylerken ağrı ya da yanma hissediyorsun.',
    ),
    'dizzy': ('You feel dizzy.', 'Başın dönüyor.'),
    'effort_keeps_growing': (
      'Singing takes more and more effort. Nothing hurts.',
      'Söylemek gittikçe daha çok çaba istiyor. Ağrı yok.',
    ),
    'high_note_needs_pushing': (
      'A high note only comes when you push.',
      'Tiz bir nota yalnız ittiğinde geliyor.',
    ),
    'mouth_dry_voice_easy': (
      'Your mouth is dry. Your voice feels easy.',
      'Ağzın kuru. Sesin rahat.',
    ),
    'urge_to_clear_throat': (
      'You feel like clearing your throat.',
      'Boğazını temizleme isteği duyuyorsun.',
    ),
    'long_block_without_a_break': (
      'You have sung a long block without a break. Your voice feels easy.',
      'Mola vermeden uzun bir blok söyledin. Sesin rahat.',
    ),
    'voice_tired_after_loud_evening': (
      'Your voice is tired after a loud evening.',
      'Gürültülü bir akşamdan sonra sesin yorgun.',
    ),
    'after_long_note_at_phrase_end': (
      'After a long note at the end of a phrase',
      'Cümle sonundaki uzun notadan sonra',
    ),
    'after_final_note_before_new_phrase': (
      'After the last note, before a new phrase',
      'Son notadan sonra, yeni cümleden önce',
    ),
    'middle_of_a_word': ('In the middle of a word', 'Bir sözcüğün ortasında'),
    'inside_a_run_of_short_notes': (
      'Inside a run of short notes',
      'Art arda gelen kısa notaların içinde',
    ),
    'between_two_tied_notes': (
      'Between two tied notes',
      'Bağla birleşen iki nota arasında',
    ),
    'after_a_comma_in_the_words': (
      'After a comma in the words',
      'Sözlerdeki virgülden sonra',
    ),
    'before_the_last_note_of_a_phrase': (
      'Right before the last note of a phrase',
      'Cümlenin son notasından hemen önce',
    ),
    'feels_like_speaking_voice': (
      'The sound feels like your speaking voice.',
      'Ses, konuşma sesin gibi geliyor.',
    ),
    'light_high_sound': (
      'The sound feels lighter and higher.',
      'Ses daha hafif ve daha yüksek geliyor.',
    ),
    'few_notes_where_the_voice_flips': (
      'There are a few notes where the voice suddenly flips. What are they called?',
      'Birkaç notada ses birden değişiyor. Bu notaların adı ne?',
    ),
    'voice_cracks_on_a_slide': (
      'Your voice cracks on a slide. What do you do next?',
      'Kaydırırken sesin çatlıyor. Sonra ne yaparsın?',
    ),
    'top_note_feels_tight': (
      'The top note feels tight. What do you do next?',
      'En tiz nota sıkışık geliyor. Sonra ne yaparsın?',
    ),
    'colour_changes_suddenly_on_the_way_up': (
      'On the way up the colour of the voice changes suddenly. Where are you?',
      'Yukarı çıkarken sesin rengi birden değişiyor. Neredesin?',
    ),
    'long_talking_day_before_practice': (
      'You talked a lot today. Your voice is not tired, and you want to practise.',
      'Bugün çok konuştun. Sesin yorgun değil ve çalışmak istiyorsun.',
    ),
    'voice_tired_after_register_work': (
      'Your voice is tired after register work.',
      'Register çalışmasından sonra sesin yorgun.',
    ),
    'softer_and_lighter_near_the_top': (
      'You sing softer and lighter near the top.',
      'Tepeye yakın daha yumuşak ve daha hafif söylüyorsun.',
    ),
    'skip_or_change_octave_when_tight': (
      'A note feels tight, so you leave it out or change the octave.',
      'Bir nota sıkışık geliyor; onu atlıyor ya da oktavını değiştiriyorsun.',
    ),
    'stop_at_first_tight_note': (
      'You end the exercise at the first tight note.',
      'Alıştırmayı ilk sıkışan notada bitiriyorsun.',
    ),
    'short_regular_sessions': (
      'You practise in short, regular sessions.',
      'Kısa ve düzenli oturumlarla çalışıyorsun.',
    ),
    'warm_up_before_range_work': (
      'You warm up before range work.',
      'Menzil çalışmasından önce ısınıyorsun.',
    ),
    'push_louder_to_reach_a_note': (
      'You push louder to reach a note.',
      'Bir notaya ulaşmak için daha gür itiyorsun.',
    ),
    'lift_chin_for_high_note': (
      'You lift your chin to reach a high note.',
      'Tiz bir notaya ulaşmak için çeneni kaldırıyorsun.',
    ),
    'press_down_for_low_note': (
      'You press down to reach a low note.',
      'Pes bir notaya ulaşmak için aşağı bastırıyorsun.',
    ),
    'beat_last_weeks_top_note': (
      'You try to beat last week’s top note.',
      'Geçen haftanın en tiz notasını geçmeye çalışıyorsun.',
    ),
    'keep_going_through_scratchy_throat': (
      'Your throat feels scratchy and you keep going.',
      'Boğazın gıcıklanıyor ve devam ediyorsun.',
    ),
    'one_note_per_syllable': (
      'Each syllable gets one note.',
      'Her heceye bir nota düşüyor.',
    ),
    'several_notes_on_one_vowel': (
      'One vowel carries several notes.',
      'Tek bir ünlü birkaç nota taşıyor.',
    ),
    'quick_stepwise_notes_on_one_syllable': (
      'Quick notes move by step on one syllable.',
      'Hızlı notalar tek hecede basamakla ilerliyor.',
    ),
    'three_notes_around_one_note': (
      'A short figure of three notes goes around a note.',
      'Üç notalık kısa bir figür bir notanın çevresinde dolaşıyor.',
    ),
    'enters_the_note_from_just_below': (
      'The voice enters the note from just below.',
      'Ses notaya hemen altından giriyor.',
    ),
    'pitch_drops_at_the_end_of_the_note': (
      'The pitch drops at the end of the note.',
      'Notanın sonunda perde aşağı iniyor.',
    ),
    'very_short_note_before_the_main_note': (
      'A very short note comes just before the main one.',
      'Asıl notadan hemen önce çok kısa bir nota geliyor.',
    ),
    'new_piece_never_heard': (
      'The piece is new. You have never heard it.',
      'Parça yeni. Onu hiç duymadın.',
    ),
    'phrases_known_no_breath_marks': (
      'You know where the phrases are, but no breath is marked yet.',
      'Cümlelerin yerini biliyorsun ama daha hiç nefes işaretli değil.',
    ),
    'one_phrase_keeps_slipping': (
      'One phrase keeps slipping.',
      'Bir cümle hep kayıyor.',
    ),
    'notes_secure_on_la': (
      'The notes feel secure on “la”.',
      'Notalar “la” ile sağlam.',
    ),
    'joins_between_phrases_break': (
      'The join between two phrases keeps breaking.',
      'İki cümlenin birleştiği yer hep kopuyor.',
    ),
  };

  static const Map<String, UiCopy> options = {
    'sing_on': ('Sing on', 'Söylemeye devam et'),
    'pause_and_rest': ('Pause and rest', 'Ara ver ve dinlen'),
    'stop_for_today': ('Stop for today', 'Bugünlük dur'),
    'sip_and_go_on': ('Sip water and go on', 'Bir yudum su iç ve devam et'),
    'quiet_break': ('Take a quiet break', 'Sessiz mola ver'),
    'end_for_today': ('End for today', 'Bugünlük bitir'),
    'shorter_lighter_session': (
      'Plan a shorter, lighter session',
      'Daha kısa ve hafif bir oturum planla',
    ),
    'breathe_here': ('Breathe here', 'Burada nefes al'),
    'keep_singing': ('Keep singing', 'Nefes almadan devam et'),
    'chest_voice': ('Chest voice', 'Göğüs sesi'),
    'head_voice': ('Head voice', 'Kafa sesi'),
    'break_area': ('The break', 'Geçiş bölgesi'),
    'lighter_and_slower': (
      'Sing lighter and slower',
      'Daha hafif ve daha yavaş söyle',
    ),
    'louder_and_harder': (
      'Sing louder and harder',
      'Daha gür ve daha sert söyle',
    ),
    'turn_back_or_skip': (
      'Turn back or leave the note out',
      'Geri dön ya da notayı atla',
    ),
    'safe_range_work': ('Safe range work', 'Güvenli menzil çalışması'),
    'forcing': ('Forcing', 'Zorlama'),
    'syllabic': ('Syllabic singing', 'Heceli söyleyiş'),
    'melisma': ('Melisma', 'Melisma'),
    'run': ('Run', 'Koşu'),
    'turn': ('Turn', 'Dönüş'),
    'scoop': ('Scoop', 'Scoop'),
    'fall_off': ('Fall-off', 'Düşüş'),
    'grace_note': ('Grace note', 'Süs notası'),
    'map_the_piece': ('Map the piece', 'Parçanın haritasını çıkar'),
    'mark_breath_points': (
      'Mark the breath points',
      'Nefes noktalarını işaretle',
    ),
    'one_phrase_slowly': (
      'Practise one phrase slowly',
      'Tek cümleyi yavaş çalış',
    ),
    'add_the_words': ('Add the words', 'Sözleri ekle'),
    'rest_now': ('Rest for today', 'Bugünlük dinlen'),
    'first_note': ('The first note', 'Birinci nota'),
    'second_note': ('The second note', 'İkinci nota'),
    'step': ('A step', 'Adım'),
    'skip': ('A skip', 'Atlama'),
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
