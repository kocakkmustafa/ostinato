import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/midi/midi_event.dart';
import 'package:ostinato/app/midi/midi_input_port.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';

import 'support/fake_midi_keyboard.dart';

/// O2-161: no note may stay on, whatever happens to the cable or the app.
/// One line per event: `on 60 v80 @10`, `off 60 @20 played`, `pedal down @5`.
String _line(MidiKeyEvent e) => switch (e) {
  MidiNoteOn() => 'on ${e.note} v${e.velocity} @${e.timeUs}',
  MidiNoteOff() => 'off ${e.note} @${e.timeUs} ${e.cause.name}',
  MidiPedal(down: true) => 'pedal down @${e.timeUs}',
  MidiPedal() => 'pedal up @${e.timeUs} ${e.cause.name}',
};

void main() {
  late FakeMidiKeyboard fake;
  late MidiKeyboard keyboard;
  late List<String> log;

  void begin() {
    fake = FakeMidiKeyboard();
    keyboard = MidiKeyboard(fake);
    log = [];
    keyboard.events.listen((e) => log.add(_line(e)));
    keyboard.start(#test);
    fake.plug();
  }

  /// testWidgets gives the fake clock the silence timer needs.
  void check(String name, Future<void> Function(WidgetTester t) body) =>
      testWidgets(name, (t) async {
        begin();
        await t.pump();
        await body(t);
        keyboard.dispose();
        await t.pump();
      });

  group('playing', () {
    check('keeps order and times', (t) async {
      fake
        ..press(60, 10)
        ..press(64, 15, velocity: 1)
        ..release(60, 20)
        ..release(64, 30);
      await t.pump();
      expect(log, [
        'on 60 v80 @10',
        'on 64 v1 @15',
        'off 60 @20 played',
        'off 64 @30 played',
      ]);
    });

    check('note on with velocity 0 is a release', (t) async {
      fake
        ..press(60, 10)
        ..press(60, 20, velocity: 0);
      await t.pump();
      expect(log, ['on 60 v80 @10', 'off 60 @20 played']);
    });

    check('running status, a split message and a clock byte inside', (t) async {
      fake
        ..send(10, [0x90, 60, 80, 62, 81])
        ..send(20, [0x90, 60])
        ..send(20, [0xF8, 0]);
      await t.pump();
      expect(log, ['on 60 v80 @10', 'on 62 v81 @10', 'off 60 @20 played']);
    });

    check('data that belongs to no note is skipped', (t) async {
      fake
        ..send(10, [60, 80])
        ..send(11, [0x90, 61, 0, 0xF0, 1, 60, 80, 0xF7, 60, 80])
        ..send(11, [0x90, 61, 0, 0xF3, 5, 62, 80])
        ..send(12, [0xC0, 5, 0xD0, 60, 0xE0, 60, 80, 0xA0, 60, 80])
        ..send(13, [0xB0, 7, 100])
        ..press(61, 14);
      await t.pump();
      expect(log, ['on 61 v80 @14']);
    });

    check('time never runs back', (t) async {
      fake
        ..press(60, 50)
        ..release(60, 40);
      await t.pump();
      expect(log, ['on 60 v80 @50', 'off 60 @50 played']);
    });

    check('a key struck twice is closed in between', (t) async {
      fake
        ..press(60, 10)
        ..press(60, 20)
        ..release(60, 30);
      await t.pump();
      expect(log, [
        'on 60 v80 @10',
        'off 60 @20 restruck',
        'on 60 v80 @20',
        'off 60 @30 played',
      ]);
    });

    check('channels are apart', (t) async {
      fake
        ..press(60, 10)
        ..release(60, 20, channel: 1)
        ..press(60, 30, channel: 1)
        ..release(60, 40);
      await t.pump();
      expect(log, ['on 60 v80 @10', 'on 60 v80 @30', 'off 60 @40 played']);
    });

    check('pedal, only when it changes', (t) async {
      fake
        ..send(10, [0xB0, 64, 127, 64, 100])
        ..send(20, [0xB0, 64, 63, 64, 0]);
      await t.pump();
      expect(log, ['pedal down @10', 'pedal up @20 played']);
    });

    check('1000 pairs, none lost, none stuck', (t) async {
      for (var i = 0; i < 1000; i++) {
        fake
          ..press(21 + i % 88, i * 10)
          ..release(21 + i % 88, i * 10 + 5);
      }
      await t.pump();
      expect(log, hasLength(2000));
      expect(log.where((l) => l.endsWith('played')), hasLength(1000));
    });
  });

  group('nothing hangs', () {
    check('cable pulled while notes and pedal sound', (t) async {
      fake
        ..press(60, 10)
        ..press(64, 11)
        ..send(12, [0xB0, 64, 127])
        ..pullCable(20);
      await t.pump();
      expect(log.skip(3), [
        'off 60 @20 sourceLost',
        'off 64 @20 sourceLost',
        'pedal up @20 sourceLost',
      ]);
      expect(keyboard.sources.value, isEmpty);

      // The late release of the pulled keyboard means nothing any more.
      fake.release(60, 21);
      fake
        ..plug()
        ..release(64, 30)
        ..press(60, 40)
        ..release(60, 50);
      await t.pump();
      expect(log.skip(6), ['on 60 v80 @40', 'off 60 @50 played']);
      expect(keyboard.sources.value.single.name, 'Test keys');
    });

    check('one of two keyboards pulled leaves the other alone', (t) async {
      fake
        ..plug('b')
        ..press(60, 10)
        ..send(11, [0x90, 62, 80], 'b')
        ..pullCable(20);
      await t.pump();
      expect(log.last, 'off 60 @20 sourceLost');
      expect(keyboard.sources.value.map((s) => s.id), ['b']);
    });

    check('the same keyboard announced again starts empty', (t) async {
      fake
        ..press(60, 10)
        ..plug()
        ..release(60, 20);
      await t.pump();
      expect(log, ['on 60 v80 @10', 'off 60 @10 sourceLost']);
    });

    check('app to the background and back', (t) async {
      fake
        ..press(60, 10)
        ..leaveApp(20);
      await t.pump();
      expect(log.last, 'off 60 @20 appLeft');
      expect(keyboard.status.value, MidiKeyboardStatus.suspended);
      expect(keyboard.sources.value, isEmpty);

      fake
        ..press(61, 25)
        ..returnToApp()
        ..plug()
        ..release(60, 30)
        ..press(62, 40)
        ..release(62, 50);
      await t.pump();
      expect(log.skip(2), ['on 62 v80 @40', 'off 62 @50 played']);
      expect(keyboard.status.value, MidiKeyboardStatus.listening);
    });

    check('a new start by the system releases what was held', (t) async {
      fake
        ..press(60, 10)
        ..returnToApp();
      await t.pump();
      expect(log.last, 'off 60 @10 stopped');
    });

    check('all notes off, on one channel only', (t) async {
      fake
        ..press(60, 10)
        ..press(61, 10, channel: 1)
        ..send(20, [0xB0, 123, 0]);
      await t.pump();
      expect(log.skip(2), ['off 60 @20 keyboardReset']);
      fake.send(30, [0xB1, 120, 0]);
      await t.pump();
      expect(log.last, 'off 61 @30 keyboardReset');
    });

    check('all notes off leaves the pedal where the foot is', (t) async {
      fake
        ..send(10, [0xB0, 64, 127])
        ..press(60, 11)
        ..send(20, [0xB0, 123, 0])
        ..send(30, [0xB0, 64, 0]);
      await t.pump();
      expect(log, [
        'pedal down @10',
        'on 60 v80 @11',
        'off 60 @20 keyboardReset',
        'pedal up @30 played',
      ]);
    });

    check('controller reset lifts the pedal, keys stay down', (t) async {
      fake
        ..press(60, 10)
        ..send(11, [0xB0, 64, 127])
        ..send(20, [0xB0, 121, 0])
        ..release(60, 30);
      await t.pump();
      expect(log.skip(2), ['pedal up @20 keyboardReset', 'off 60 @30 played']);
    });

    check('system reset', (t) async {
      fake
        ..press(60, 10)
        ..send(20, [0xFF, 62, 80]);
      await t.pump();
      expect(log, ['on 60 v80 @10', 'off 60 @20 keyboardReset']);
    });

    check('a keyboard that stops reporting is let go', (t) async {
      fake
        ..send(5, [0xFE])
        ..press(60, 10);
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 300));
        fake.send(20 + i, [0xFE]);
      }
      expect(log, ['on 60 v80 @10']);
      await t.pump(const Duration(milliseconds: 1000));
      expect(log, hasLength(1));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump();
      expect(log.last, 'off 60 @29 silent');
    });

    check('any message shows that the keyboard is alive', (t) async {
      fake
        ..send(5, [0xFE])
        ..press(60, 10);
      for (var i = 0; i < 5; i++) {
        // In the last 100 ms before the release.
        await t.pump(const Duration(milliseconds: 1000));
        await t.pump(const Duration(milliseconds: 50));
        i.isEven ? fake.send(20 + i, [0xF8]) : fake.press(62, 20 + i);
      }
      await t.pump();
      expect(log.where((l) => l.startsWith('off 60')), isEmpty);
    });

    check('a keyboard that never reports may stay silent', (t) async {
      fake.press(60, 10);
      await t.pump(const Duration(minutes: 1));
      expect(log, hasLength(1));
    });

    check('stop, and start again', (t) async {
      fake.press(60, 10);
      keyboard
        ..start(#test) // Already on: one listener only.
        ..stop(#test);
      await t.pump();
      expect(log.last, 'off 60 @10 stopped');
      expect(keyboard.status.value, MidiKeyboardStatus.off);
      expect((fake.listens, fake.cancels, fake.isOpen), (1, 1, false));

      keyboard.start(#test);
      await t.pump();
      fake
        ..plug()
        ..press(62, 20);
      await t.pump();
      expect(log.last, 'on 62 v80 @20');
    });

    check('stop from inside a listener', (t) async {
      keyboard.events.listen((e) {
        if (e is MidiNoteOn) keyboard.stop(#test);
      });
      fake
        ..press(60, 10)
        ..press(61, 11);
      await t.pump();
      expect(log, [
        'on 60 v80 @10',
        'on 61 v80 @11',
        'off 60 @11 stopped',
        'off 61 @11 stopped',
      ]);
    });

    check('a fault of the system, then a new try', (t) async {
      fake
        ..press(60, 10)
        ..fail();
      await t.pump();
      expect(log.last, 'off 60 @10 stopped');
      expect(keyboard.status.value, MidiKeyboardStatus.unavailable);
      expect(fake.isOpen, isFalse);
      keyboard.start(#test);
      expect(keyboard.status.value, MidiKeyboardStatus.listening);
      await t.pump();
      fake
        ..plug()
        ..press(62, 20);
      await t.pump();
      expect(log.last, 'on 62 v80 @20');
    });

    check('a stream that ends is a fault too', (t) async {
      fake
        ..press(60, 10)
        ..end();
      await t.pump();
      expect(log.last, 'off 60 @10 stopped');
      expect(keyboard.status.value, MidiKeyboardStatus.unavailable);
      keyboard.start(#test);
      await t.pump();
      expect((fake.listens, fake.isOpen), (2, true));
    });

    check('a screen that stops when the keyboard goes has the last word', (
      t,
    ) async {
      keyboard.sources.addListener(() {
        if (keyboard.sources.value.isEmpty) keyboard.stop(#test);
      });
      fake.leaveApp(20);
      await t.pump();
      expect(keyboard.status.value, MidiKeyboardStatus.off);
      expect(fake.isOpen, isFalse);
    });
  });

  testWidgets('dispose is final', (t) async {
    begin();
    await t.pump();
    fake.press(60, 10);
    keyboard
      ..dispose()
      ..dispose()
      ..start(#test);
    await t.pump();
    expect(log.last, 'off 60 @10 stopped');
    expect(fake.listens, 1);
  });

  group('the wire', () {
    test('every event of the native parts', () {
      expect(
        midiInputEventFromWire(const {'type': 'ready'}),
        isA<MidiInputReady>(),
      );
      expect(
        midiInputEventFromWire(const {'type': 'suspended', 'timeUs': 4}),
        isA<MidiInputSuspended>().having((e) => e.timeUs, 'timeUs', 4),
      );
      expect(
        midiInputEventFromWire(const {
          'type': 'connected',
          'id': 'a',
          'name': 'Keys',
          'bluetooth': false,
        }),
        isA<MidiSourceConnected>().having(
          (e) => e.source,
          'source',
          const MidiSource(id: 'a', name: 'Keys'),
        ),
      );
      expect(
        midiInputEventFromWire(const {'type': 'lost', 'id': 'a', 'timeUs': 5}),
        isA<MidiSourceLost>()
            .having((e) => e.sourceId, 'id', 'a')
            .having((e) => e.timeUs, 'timeUs', 5),
      );
      expect(
        midiInputEventFromWire({
          'type': 'bytes',
          'id': 'a',
          'timeUs': 6,
          'bytes': Uint8List.fromList([1]),
        }),
        isA<MidiBytes>()
            .having((e) => e.sourceId, 'id', 'a')
            .having((e) => e.timeUs, 'timeUs', 6)
            .having((e) => e.bytes, 'bytes', [1]),
      );
      expect(
        () => midiInputEventFromWire(const {'type': 'lost', 'id': 'a'}),
        throwsFormatException,
      );
      expect(
        () => midiInputEventFromWire(const {
          'type': 'connected',
          'id': 'a',
          'name': 'Keys',
        }),
        throwsFormatException,
        reason: 'which way it is connected is never guessed',
      );
    });

    test('a keyboard without a name', () {
      MidiSource read(String name, [Object? model]) =>
          (midiInputEventFromWire({
                    'type': 'connected',
                    'id': 'a',
                    'name': name,
                    'bluetooth': false,
                    'model': ?model,
                  })
                  as MidiSourceConnected)
              .source;
      expect(
        read('P-1', 'Maker/P-1'),
        const MidiSource(id: 'a', name: 'P-1', model: 'Maker/P-1'),
      );
      expect(
        read('Maker', ''),
        const MidiSource(id: 'a', name: 'Maker', model: ''),
      );
      expect(read('  '), const MidiSource(id: 'a', name: ''));
      expect(read(' Keys '), const MidiSource(id: 'a', name: ' Keys '));
      expect(() => read('P-1', 5), throwsFormatException);
    });

    testWidgets('the real channel, error included', (t) async {
      MockStreamHandlerEventSink? sink;
      t.binding.defaultBinaryMessenger.setMockStreamHandler(
        PlatformMidiInputPort.channel,
        MockStreamHandler.inline(
          onListen: (_, events) {
            sink = events;
          },
        ),
      );
      final real = MidiKeyboard(const PlatformMidiInputPort());
      final heard = <String>[];
      real.events.listen((e) => heard.add(_line(e)));
      real.start(#test);
      await t.pump();
      sink!
        ..success({'type': 'ready'})
        ..success({
          'type': 'connected',
          'id': 'a',
          'name': '',
          'bluetooth': false,
        })
        ..success({
          'type': 'bytes',
          'id': 'a',
          'timeUs': 7,
          'bytes': Uint8List.fromList([0x90, 60, 80]),
        })
        ..error(code: 'midi_unavailable');
      await t.pump();
      await t.pump();
      expect(heard, ['on 60 v80 @7', 'off 60 @7 stopped']);
      expect(real.status.value, MidiKeyboardStatus.unavailable);
      real.dispose();
    });
  });

  group('the switch', () {
    test('ships open', () => expect(ostinatoMidiKeyboardAvailable, isTrue));

    testWidgets('closed: no keyboard, the phone is not asked', (t) async {
      final port = FakeMidiKeyboard();
      MidiKeyboard? seen;
      await t.pumpWidget(
        MidiKeyboardHost(
          available: false,
          port: port,
          child: Builder(
            builder: (context) {
              seen = MidiKeyboardHost.maybeOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(seen, isNull);
      expect(port.listens, 0);
    });

    testWidgets('open: off until a screen starts it, gone with the app', (
      t,
    ) async {
      final port = FakeMidiKeyboard();
      MidiKeyboard? seen;
      await t.pumpWidget(
        MidiKeyboardHost(
          available: true,
          port: port,
          child: Builder(
            builder: (context) {
              seen = MidiKeyboardHost.maybeOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(seen!.status.value, MidiKeyboardStatus.off);
      expect(port.listens, 0);
      seen!.start(#test);
      expect(port.isOpen, isTrue);
      await t.pumpWidget(const SizedBox());
      expect(port.isOpen, isFalse);
    });
  });
}
