// OST-016: 2.0 ships guitar only in `library.json` (voice and piano left the
// product). The code that still handles "an instrument whose course is not
// open" (the stage "other practice" layer, the closed-instrument route guard) stays in `lib/` for 2.x and must stay TESTED
// (coverage). This helper builds a TEST-ONLY repository: the real
// `library.json` plus three minimal `voice`, `piano` and `violin` entries (a one-
// or two-lesson "Foundations" course each; no measurement or reference data).
//
// How: `ContentRepository.load()` reads `rootBundle`; for the duration of that
// one call the `flutter/assets` channel answers `library.json` with the
// fixture, the posture contract with one more entry (no course, no contract in
// the real file: the violin borrows the guitar's; and every other key from the real file on disk), then the channel
// and the bundle cache are restored. Nothing under `lib/` or `assets/` changes.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';

const String _libraryKey = 'assets/content/library.json';
const String _contractKey = 'assets/config/posture-contract.json';

/// Of the three added entries the one whose course is closed in the release: an
/// instrument this app has no course for. The voice and piano courses are open
/// (O2-158, O2-164), but as courses of lessons with their own way in, not as
/// entries of `library.json`.
const List<String> closedInstrumentFixtureIds = <String>['violin'];

Map<String, dynamic> _closedEntry(
  String id,
  String name, {
  String gap = '',
  String? starter,
  List<Map<String, dynamic>> lessons = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'id': id,
  'displayName': name,
  'status': 'live',
  'rulesetId': id,
  'starterLessonId': ?starter,
  'blurb': 'Test fixture: an instrument whose course is not open.',
  'honesty': <String, dynamic>{
    'measured': <String>[],
    'notMeasured': <String>[],
    if (gap.isNotEmpty) 'instrumentSpecificGap': gap,
  },
  'courses': <dynamic>[
    if (lessons.isNotEmpty)
      <String, dynamic>{
        'id': '$id.foundations',
        'displayName': 'Foundations',
        'level': 'beginner',
        'goal': 'Test fixture.',
        'estimatedMinutes': 9,
        'lessons': lessons,
      },
  ],
};

/// A voice gap line that differs from the piano one (the "every live
/// instrument sees a DIFFERENT gap sentence" rule needs two distinct ones).
const String voiceGapSource =
    'Test fixture, voice: pitch and sustain are not judged here, and nothing '
    'about a real singing voice is measured in this build.';

/// The exact English sources of the piano hand-limits copy that `lib/`
/// (`catalog_copy_tr.dart`, Turkish) still carries for 2.x. They are the
/// strings the piano Turkish-copy test binds to (it was bound to the shipped
/// `library.json` entry before OST-016 removed it).
const String pianoGapSource =
    'Wrists, fingers and hand shape. The pose model includes wrists and '
    'coarse hand points, but Ostinato has no live hand-shape measurement or '
    'teacher reference, so it cannot judge a collapsed wrist.';
const String pianoHandsLockedReasonSource =
    'The pose model includes wrists and coarse index, pinky and thumb '
    'points, but not finger joints. Ostinato has no live hand-shape '
    'measurement built from those points and no teacher reference for a '
    'good wrist. We cannot judge wrist collapse, flat fingers or hand shape '
    'until a suitable measurement and reference are validated.';
const String pianoHandsUnblockedBySource =
    'A validated hand-shape measurement and a teacher reference. The '
    'existing pose points include the wrist and coarse hand tips, but do '
    'not resolve finger joints; whether they can support these judgments '
    'has not been shown.';

Future<ContentRepository> loadRepoWithClosedInstruments() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final Map<String, dynamic> lib =
      jsonDecode(File(_libraryKey).readAsStringSync()) as Map<String, dynamic>;
  (lib['disciplines'] as List<dynamic>)
    ..add(
      _closedEntry(
        'voice',
        'Voice',
        gap: voiceGapSource,
        // A scored (posture) starter lesson: the library "start here" strip
        // shows its "REFERENCE" chip (the shipped guitar starter is a guide).
        starter: 'voice.foundations.posture',
        lessons: <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'voice.foundations.camera_space',
            'displayName': 'Camera and space',
            'techniques': <String>[],
            'focus': 'setup',
            'minutes': 3,
          },
          <String, dynamic>{
            'id': 'voice.foundations.posture',
            'displayName': 'How you stand before you sing',
            'techniques': <String>[],
            'focus': 'posture',
            'minutes': 5,
          },
        ],
      ),
    )
    ..add(
      _closedEntry(
        'piano',
        'Piano',
        gap: pianoGapSource,
        lessons: <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'piano.foundations.camera_space',
            'displayName': 'Camera and space',
            'techniques': <String>[],
            'focus': 'setup',
            'minutes': 3,
          },
          <String, dynamic>{
            'id': 'piano.foundations.hands_and_wrists',
            'displayName': 'Wrists, fingers, hand shape',
            'techniques': <String>[],
            'focus': 'posture',
            'minutes': 6,
            'status': 'locked',
            'lockedReason': pianoHandsLockedReasonSource,
            'promotionPath': <String, dynamic>{
              'unblockedBy': pianoHandsUnblockedBySource,
            },
          },
        ],
      ),
    )
    ..add(
      _closedEntry(
        'violin',
        'Violin',
        gap: 'Test fixture, violin: nothing about a violin is judged here.',
        starter: 'violin.foundations.posture',
        lessons: <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'violin.foundations.posture',
            'displayName': 'How you hold the violin',
            'techniques': <String>[],
            'focus': 'posture',
            'minutes': 5,
          },
        ],
      ),
    );
  return _loadWithLibrary(lib);
}

/// The real `library.json` with the OPEN guitar's "start here" lesson swapped
/// to [lessonId] (a lesson of that discipline). Test-only: it makes the
/// library starter row show another lesson kind (the shipped starter is a
/// guide; `validate_starters.py` allows a scored one, so the row's "REFERENCE"
/// chip is real behaviour that shipped data does not reach).
Future<ContentRepository> loadRepoWithGuitarStarter(String lessonId) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final Map<String, dynamic> lib =
      jsonDecode(File(_libraryKey).readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> guitar = (lib['disciplines'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> d) => d['id'] == 'guitar');
  guitar['starterLessonId'] = lessonId;
  return _loadWithLibrary(lib);
}

Future<ContentRepository> _loadWithLibrary(Map<String, dynamic> lib) async {
  final contract =
      jsonDecode(File(_contractKey).readAsStringSync()) as Map<String, dynamic>;
  final fixtures = {
    _libraryKey: utf8.encode(jsonEncode(lib)),
    _contractKey: utf8.encode(
      jsonEncode({
        for (final id in closedInstrumentFixtureIds) id: contract['guitar'],
        ...contract,
      }),
    ),
  };
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMessageHandler('flutter/assets', (ByteData? message) async {
    final String key = Uri.decodeFull(
      utf8.decode(message!.buffer.asUint8List()),
    );
    final Uint8List bytes = fixtures[key] ?? File(key).readAsBytesSync();
    return ByteData.sublistView(bytes);
  });
  rootBundle.evict(_libraryKey);
  rootBundle.evict(_contractKey);
  try {
    return await ContentRepository.load();
  } finally {
    messenger.setMockMessageHandler('flutter/assets', null);
    rootBundle.evict(_libraryKey);
    rootBundle.evict(_contractKey);
  }
}
