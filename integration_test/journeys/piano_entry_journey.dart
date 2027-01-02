import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/midi/midi_input_port.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import '../support/journey.dart';

/// The piano course from its entry to the first result, signed out, with
/// everything as shipped. The keys are made up: they come in where the phone
/// hands its keyboards to the app. A real keyboard, on a cable or over
/// Bluetooth, and what the microphone hears of a real piano are for a person
/// with a real phone.
const _lesson = 'pno-s1-m01-05';

/// The written line of [_lesson]: C4 up to G4 and back.
const _line = [60, 62, 64, 65, 67, 65, 64, 62, 60];

Finder _key(String key) => find.byKey(Key(key));

/// The phone's keyboards, made up, on the app's own channel.
final class _MadeUpKeys {
  _MadeUpKeys(this._tester) {
    _messenger.setMockStreamHandler(
      PlatformMidiInputPort.channel,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          _sink = sink;
          sink.success({'type': 'ready'});
        },
        onCancel: (_) => _sink = null,
      ),
    );
  }

  final WidgetTester _tester;
  MockStreamHandlerEventSink? _sink;
  int _timeUs = 0;

  TestDefaultBinaryMessenger get _messenger =>
      _tester.binding.defaultBinaryMessenger;

  void plug() => _sink!.success({
    'type': 'connected',
    'id': 'made-up',
    'name': 'Made-up keys',
    'bluetooth': false,
  });

  /// Every key pressed for half a second, one a second.
  void play(List<int> keys) {
    for (final key in keys) {
      _timeUs += 1000000;
      _send(_timeUs, 0x90, key, 80);
      _send(_timeUs + 500000, 0x80, key, 0);
    }
  }

  void _send(int timeUs, int kind, int key, int force) => _sink!.success({
    'type': 'bytes',
    'id': 'made-up',
    'timeUs': timeUs,
    'bytes': Uint8List.fromList([kind, key, force]),
  });

  void takeAway() =>
      _messenger.setMockStreamHandler(PlatformMidiInputPort.channel, null);
}

String _text(WidgetTester t, Finder text) => t.widget<Text>(text).data!;

void pianoEntryJourneys() {
  journey('piano: entry, lesson, made-up keys, result', (j) async {
    expect(ostinatoPianoAvailable, isTrue);
    expect(ostinatoMidiKeyboardAvailable, isTrue);
    final keys = _MadeUpKeys(j.tester);
    addTearDown(keys.takeAway);
    await j.start(welcomed: true);
    await j.until(find.byType(StageHomeScreen), 'the stage opens');
    await j.tap(_key('stage-handle-other'), 'another practice');
    await j.until(_key('stage-instr-pno'), 'the piano course has its entry');
    await j.picture('piano-1-entry');
    await j.tap(_key('stage-instr-pno'), 'the piano course');
    final course = find.byType(V1PracticeListScreen);
    await j.until(course, 'the course opens');
    await j.scrollTo(_key('v1-practice-$_lesson'), course);
    await j.picture('piano-2-course');
    await j.tap(_key('v1-practice-$_lesson'), 'a lesson of the free level');
    final reader = find.byType(V1LessonReaderScreen);
    await j.until(reader, 'the lesson opens');
    await j.scrollTo(_key('v1-reader-piano'), reader);
    await j.picture('piano-3-lesson');
    await j.tap(_key('v1-reader-piano'), 'at the piano');
    final page = find.byType(PianoTaskScreen);
    await j.until(page, 'the piano page opens');

    // Without a keyboard the app would listen; with one it takes the keys.
    await j.scrollTo(_key('piano-in-use'), page);
    expect(
      _text(j.tester, _key('piano-in-use')),
      contains(PianoCopy.microphone.$1),
    );
    keys.plug();
    await j.settle();
    expect(_text(j.tester, _key('piano-in-use')), contains('Made-up keys'));
    await j.picture('piano-4-keyboard');

    Future<void> play(List<int> line, int right) async {
      await j.scrollTo(_key('piano-start'), page);
      await j.tap(_key('piano-start'), 'start');
      await j.until(_key('piano-status'), 'the app waits for the keys');
      keys.play(line);
      await j.settle();
      // Only a line with every key right ends by itself.
      if (right < _line.length) await j.tap(_key('piano-done'), 'done');
      // The result stands at the top of the page, above the start button.
      await j.tester.fling(
        find.descendant(of: page, matching: find.byType(Scrollable)).first,
        const Offset(0, 500),
        8000,
      );
      await j.settle();
      await j.until(_key('piano-result'), 'the line ends with a result');
      await j.scrollTo(_key('piano-judged-by'), page);
      expect(
        find.text(
          PianoCopy.rightKeys.$1
              .replaceFirst('{v0}', '$right')
              .replaceFirst('{v1}', '${_line.length}'),
        ),
        findsOneWidget,
      );
      expect(
        _text(j.tester, _key('piano-judged-by')),
        contains('Made-up keys'),
      );
    }

    await play(_line, _line.length);
    await j.picture('piano-5-result');
    // One wrong key is one less.
    await play([..._line.take(4), 66, ..._line.skip(5)], _line.length - 1);
    await j.picture('piano-6-one-wrong');
  });
}
