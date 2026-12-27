// O2-165 · the piano pilot: what is measured, against which limits, and what
// the judge has to say. Not part of the app. `tool/piano_pilot_probe.dart` runs
// it on a device, `test/o2_165_piano_pilot_test.dart` with stand-ins.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/midi/midi_event.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/src/rust/api.dart';

/// Written down on 2026-12-24, before anything was measured. The first three
/// are the roadmap's (section 10, piano); the others say what the judge's own
/// rules (`rust/src/practice/key_judge.rs`) have to give.
abstract final class PilotLimits {
  static const pairs = 1000;

  /// A key that stays on although the player let it go.
  static const stuckKeys = 0;

  /// Of the pairs: one is lost when its key-down or its release is.
  static const lostShare = .005;

  /// From the key to the finished frame, 95 of 100, on a cable. Over Bluetooth
  /// 100 ms; this pilot has no Bluetooth.
  static const responseP95Ms = 50.0;

  /// Two time stamps of one message.
  static const stampUs = 1000;

  /// The judge calls keys "together" up to this spread.
  static const togetherMs = 80.0;

  /// The judge still takes a late key up to here.
  static const lateMs = 260.0;

  /// The stand-in for the player has to be this exact, or the run says nothing.
  /// A quarter is held for 850 ms here and counts from 700 on.
  static const playerMs = 70.0;
}

typedef PilotFrame = ({int beganUs, int endUs});

/// What the pilot needs around it: a device, or a test.
abstract interface class PilotStage {
  /// `debug` or `profile`: a number says nothing without it.
  String get build;

  MidiKeyboard get keyboard;
  KeyJudge get judge;

  Future<void> plug();
  Future<void> unplug();

  /// One message of the virtual keyboard; answers with its time stamp in
  /// microseconds. Throws when nobody listens yet.
  Future<int> send(int status, int key, int value);

  /// This side's own clock; it may have another zero than the time stamps.
  int get clockUs;
  Future<void> wait(Duration time);

  /// Puts the page of [task] on the screen, fresh.
  Future<void> open(PianoTask task);

  /// When the next frame for which [shown] holds began and was finished, on
  /// [clockUs]. Null: there was none, or its end was not reported.
  Future<PilotFrame?> frameShowing(bool Function() shown);
}

/// The widget with this key on the screen.
T? onScreen<T extends Widget>(String key) {
  T? found;
  void look(Element e) {
    if (found != null) return;
    final w = e.widget;
    if (w is T && w.key == Key(key)) {
      found = w;
    } else {
      e.visitChildren(look);
    }
  }

  WidgetsBinding.instance.rootElement?.visitChildren(look);
  return found;
}

ScrollPosition? _scroll() {
  ScrollPosition? found;
  void look(Element e) {
    if (found != null) return;
    if (e is StatefulElement && e.state is ScrollableState) {
      found = (e.state as ScrollableState).position;
    } else {
      e.visitChildren(look);
    }
  }

  WidgetsBinding.instance.rootElement?.visitChildren(look);
  return found;
}

/// A lesson with one line for two hands. The course is not in the package while
/// piano is closed, so the pilot brings its own.
PianoTask pilotTask({
  String? sequence,
  String? right,
  String? left,
  int bpm = 70,
}) {
  Map<String, String> text(String s) => {'en': s, 'tr': s};
  final three = [for (var i = 0; i < 3; i++) text('Piano pilot')];
  return PianoTask.of(
    V1Lesson.fromJson({
      'id': 'pno-s2-m08-07',
      'title': text('Piano pilot'),
      'goal': text('Piano pilot'),
      'explanation': three,
      'referenceAudio': {
        'kinds': ['S'],
        'brief': text('Piano pilot'),
      },
      'practice': {
        'measurement': ['M'],
        'engineSteps': [sequence == null ? 'A6p' : 'A6'],
        'task': text('Piano pilot'),
        'hands': {'right': ?right, 'left': ?left},
        // Asked for beside `hands`; only `A6` may listen to it.
        'sequence': sequence ?? 'C4',
        'tempo': {'open': bpm, 'target': bpm},
        'pass': {'levelDefault': true},
      },
      'fallback': 'selfCheck',
      'safety': ['Ç', 'P1'],
      'prerequisites': <String>[],
      'selfCheck': three,
      'commonErrors': [
        {'error': text('Piano pilot'), 'fix': text('Piano pilot')},
      ],
      'adaptation': text('Piano pilot'),
      'minutes': 10,
      'expertPending': true,
    }),
  )!;
}

/// `pno-s2-m08-07` of the course, note for note (the test compares them): two
/// keys held in the left hand under a melody.
PianoTask pilotLesson() => pilotTask(
  right: 'E4 D4 E4 F4 | G4:h F4 E4 | D4 E4 F4 D4 | C4:w',
  left: 'C3/G3:w | C3/G3:w | C3/G3:w | C3/G3:w',
  bpm: 60,
);

/// Ten keys in two bars: short enough to stay on the screen.
PianoTask pilotLine() =>
    pilotTask(right: 'C4 D4 E4 F4 | G4 F4 E4 D4', left: 'C3:w | G2:w');

/// One key at a time: the page offers the microphone for it too, so a change
/// over to it would be seen.
PianoTask pilotSingleLine() => pilotTask(
  right: 'C4 D4 E4 F4 | G4 F4 E4 D4',
  sequence: 'C4 D4 E4 F4 | G4 F4 E4 D4',
);

/// [share] of the values are not larger (nearest rank). [values] not empty.
double percentile(List<double> values, double share) {
  final sorted = [...values]..sort();
  return sorted[(share * sorted.length).ceil().clamp(1, sorted.length) - 1];
}

String _ms(double v) => v.toStringAsFixed(1);

typedef _Heard = ({MidiKeyEvent event, int atUs});
typedef _Sent = ({bool on, int key, int stampUs});

final class PianoPilot {
  PianoPilot(
    this.stage,
    this.say, {
    this.pairs = PilotLimits.pairs,
    this.shown = 200,
  });

  final PilotStage stage;
  final void Function(String line) say;
  final int pairs;

  /// How many keys are followed to the screen.
  final int shown;

  int passed = 0, failed = 0;
  final _heard = <_Heard>[];

  /// Own clock minus time stamp, never more than the truth: so a time from a
  /// stamp to the own clock is never too short. And how much too long it can be.
  int _offsetUs = -(1 << 60), _offsetErrorUs = 0;

  /// After a part that did not end nothing more is said.
  bool _over = false;

  void _say(String line) {
    if (!_over) say(line);
  }

  Future<void> run() async {
    _say('LIMITS, written down before measuring:');
    _say('BUILD ${stage.build}');
    _say(
      'stuck keys ${PilotLimits.stuckKeys} · lost pairs at most '
      '${PilotLimits.lostShare * 100} % · key to finished frame, 95 of 100, at '
      'most ${PilotLimits.responseP95Ms} ms (cable)',
    );
    _say(
      'together up to ${PilotLimits.togetherMs} ms · a late key counts up to '
      '${PilotLimits.lateMs} ms · the pedal holds no key',
    );
    final sub = stage.keyboard.events.listen(
      (e) => _heard.add((event: e, atUs: stage.clockUs)),
    );
    stage.keyboard.start(this);
    try {
      await stage.unplug();
      var refused = '';
      try {
        await stage.plug();
      } on Object catch (e) {
        refused = 'the system refused the virtual keyboard: $e';
      }
      final found = _check(
        'keyboard found',
        refused.isEmpty && await _plays(),
        refused,
      );
      final others = [
        for (final s in stage.keyboard.sources.value)
          if (!_ours(s)) s.name,
      ];
      // The page would listen to the other one.
      if (found &&
          _check(
            'no other keyboard connected',
            others.isEmpty,
            others.join(', '),
          )) {
        for (final (name, part) in [
          ('loss and order', _loss),
          ('key to screen', _response),
          ('cable pulled in a run', _lost),
          ('pedal', _pedal),
          ('keys together', _together),
          ('second hand late', _late),
          ('lesson', _lesson),
        ]) {
          _say('PART $name');
          // A key left down by the part before is no fault of this one.
          if (!_check('$name: keyboard ready', await _replug())) continue;
          try {
            await part().timeout(const Duration(minutes: 5));
          } on TimeoutException {
            _check('$name: ended in time (screen dark, app away?)', false);
            break;
          } on Object catch (e) {
            _check('$name: no fault', false, '$e');
          }
        }
      }
    } on Object catch (e) {
      _check('no fault', false, '$e');
    }
    await stage.unplug();
    stage.keyboard.stop(this);
    unawaited(sub.cancel());
    _say(
      'NOT SHOWN: a real phone, a real cable or keyboard, Bluetooth, sound,',
    );
    _say(
      'the page with the click. From "pedal" on the judge was asked directly.',
    );
    _say('No student and no other outside person took part.');
    _say('DONE passed=$passed failed=$failed');
    _over = true;
  }

  bool _check(String name, bool ok, [String detail = '']) {
    ok ? passed++ : failed++;
    _say('${ok ? 'PASS' : 'FAIL'} $name${detail.isEmpty ? '' : ' · $detail'}');
    return ok;
  }

  // The keyboard -------------------------------------------------------------

  Future<_Sent> _send(int status, int key, int value) async {
    final before = stage.clockUs;
    final stamp = await stage.send(status, key, value);
    final after = stage.clockUs;
    if (before - stamp > _offsetUs) {
      _offsetUs = before - stamp;
      _offsetErrorUs = after - before;
    }
    return (on: status == 0x90, key: key, stampUs: stamp);
  }

  Future<_Sent> _down(int key) => _send(0x90, key, 80);
  Future<_Sent> _up(int key) => _send(0x80, key, 0);

  Future<bool> _until(bool Function() ok, {int ms = 10000}) async {
    for (var waited = 0; !ok(); waited += 20) {
      if (waited >= ms) return false;
      await stage.wait(const Duration(milliseconds: 20));
    }
    return true;
  }

  Future<void> _waitUntil(int clockUs) async {
    final left = clockUs - stage.clockUs;
    if (left > 0) await stage.wait(Duration(microseconds: left));
  }

  bool _ours(MidiSource s) => s.name.contains('Virtual Keyboard');

  bool get _connected => stage.keyboard.sources.value.any(_ours);

  Future<bool> _replug() async {
    await stage.unplug();
    if (!await _until(() => !_connected)) return false;
    await stage.plug();
    return _plays();
  }

  /// Connected is announced before the system has opened the way.
  Future<bool> _plays() async {
    if (!await _until(() => _connected)) return false;
    for (var i = 0; i < 40; i++) {
      _heard.clear();
      try {
        await _down(100);
        await _up(100);
      } on Object {
        // Not open yet.
      }
      if (await _until(() => _heard.length == 2, ms: 1000)) {
        _heard.clear();
        return true;
      }
    }
    return false;
  }

  /// The keys heard since the last clearing, as the app hands them to the judge.
  List<KeyRunPress> _presses(int zeroUs) {
    final downs = <MidiNoteOn>[];
    final ups = <int, int>{};
    for (final h in _heard) {
      switch (h.event) {
        case final MidiNoteOn e:
          downs.add(e);
        case final MidiNoteOff e:
          final i = downs.lastIndexWhere((d) => d.note == e.note);
          if (i >= 0 && e.cause.isPlayed) ups[i] = e.timeUs;
        case MidiPedal():
      }
    }
    return [
      for (final (i, d) in downs.indexed)
        KeyRunPress(
          midi: d.note,
          downMs: (d.timeUs - zeroUs) / 1000,
          upMs: ups[i] == null ? null : (ups[i]! - zeroUs) / 1000,
        ),
    ];
  }

  // The parts ----------------------------------------------------------------

  Future<void> _loss() async {
    _heard.clear();
    final sent = <_Sent>[];
    for (var i = 0; i < pairs; i++) {
      final key = 21 + i % 88;
      sent
        ..add(await _down(key))
        ..add(await _up(key));
    }
    await _until(() => _heard.length >= sent.length, ms: 5000);
    // What came is looked up in what was sent: the same key, the nearest stamp.
    final by = <(bool, int), List<int>>{};
    for (final (i, s) in sent.indexed) {
      (by[(s.on, s.key)] ??= []).add(i);
    }
    final came = <int>{}, on = <int>{};
    var last = -1, strange = 0, worst = 0, stuck = 0;
    for (final h in _heard) {
      final (down, key, played) = switch (h.event) {
        final MidiNoteOn e => (true, e.note, true),
        final MidiNoteOff e => (false, e.note, e.cause.isPlayed),
        MidiPedal() => (false, -1, true),
      };
      if (!played) {
        // The app ended this key itself: its release never came.
        stuck++;
        on.remove(key);
        continue;
      }
      int off(int i) => (h.event.timeUs - sent[i].stampUs).abs();
      final all = by[(down, key)];
      final i = all?.reduce((a, b) => off(b) < off(a) ? b : a);
      if (i == null || !came.add(i) || i < last) {
        strange++;
        continue;
      }
      last = i;
      down ? on.add(key) : on.remove(key);
      if (off(i) > worst) worst = off(i);
    }
    stuck += on.length;
    var lost = 0;
    for (var i = 0; i < sent.length; i += 2) {
      if (!came.contains(i) || !came.contains(i + 1)) lost++;
    }
    _say('| pairs sent | lost pairs | out of order | stuck keys |');
    _say('| $pairs | $lost | $strange | $stuck |');
    final any = came.isNotEmpty;
    _check('no stuck key', any && stuck <= PilotLimits.stuckKeys);
    _check('loss', lost <= pairs * PilotLimits.lostShare);
    _check('order', any && strange == 0);
    _check(
      'time stamps kept',
      any && worst <= PilotLimits.stampUs,
      any ? '$worst us' : 'nothing came',
    );
  }

  ButtonStyleButton? get _start => onScreen<ButtonStyleButton>('piano-start');

  /// Scrolls until [ok]: on a small screen a part of the page is not built.
  Future<bool> _reach(bool Function() ok) => _until(() {
    if (ok()) return true;
    final scroll = _scroll();
    if (scroll != null && scroll.hasContentDimensions) {
      final next = scroll.pixels + 200;
      scroll.jumpTo(next > scroll.maxScrollExtent ? 0 : next);
    }
    return false;
  });

  /// Starts a run without the click on the page. False: the page did not.
  Future<bool> _startRun(PianoTask task) async {
    await stage.open(task);
    if (!await _reach(() => _start?.onPressed != null)) return false;
    _start!.onPressed!();
    if (!await _until(() => onScreen('piano-done') != null)) return false;
    _scroll()?.jumpTo(0);
    await stage.wait(const Duration(milliseconds: 100));
    _heard.clear();
    return true;
  }

  bool _marked(int note) =>
      onScreen<Text>('piano-note-$note')?.data?.endsWith('✓') ?? false;

  /// Real page, real judge: from the time stamp of the key to the end of the
  /// frame in which its note has the mark.
  Future<void> _response() async {
    final task = pilotLine();
    final keys = [for (final n in task.schedule(stage.judge).notes) n.midi];
    // How late this machine is by itself: read the numbers below beside it.
    final idle = <double>[];
    for (var i = 0; i < 50; i++) {
      final from = stage.clockUs;
      await stage.wait(const Duration(milliseconds: 20));
      idle.add((stage.clockUs - from) / 1000 - 20);
    }
    final arrival = <(int, int)>[];
    final frames = <(int, Future<PilotFrame?>)>[];
    var finished = 0;
    var results = 0, runs = 0;
    for (; frames.length < shown; runs++) {
      if (!await _startRun(task)) {
        _check('the page starts a run', false);
        return;
      }
      for (final (i, key) in keys.indexed) {
        // Asked for before the key is sent, so that no frame is missed.
        final frame = stage.frameShowing(() => _marked(i));
        unawaited(frame.then((_) => finished++));
        final sent = await _down(key);
        frames.add((sent.stampUs, frame));
        await stage.wait(const Duration(milliseconds: 70));
        // The release of the last key ends the run and moves the page.
        await _until(() => _marked(i), ms: 3000);
        for (final h in _heard) {
          final e = h.event;
          if (e is MidiNoteOn &&
              e.note == key &&
              (e.timeUs - sent.stampUs).abs() <= PilotLimits.stampUs) {
            arrival.add((sent.stampUs, h.atUs));
          }
        }
        await _up(key);
        await stage.wait(const Duration(milliseconds: 70));
      }
      if (await _until(() => onScreen('piano-result') != null, ms: 3000)) {
        results++;
      }
    }
    if (!await _until(() => finished == frames.length, ms: 15000)) {
      _check('every frame was reported', false);
      return;
    }
    final seen = <double>[];
    double since(int stamp, int at) => (at - _offsetUs - stamp) / 1000;
    final came = [for (final (stamp, at) in arrival) since(stamp, at)];
    // Every key by itself: where the slow ones lie, and where their time went.
    _say('EACH KEY, ms to the app / to the start of its frame / to its end:');
    final heard = {for (final (stamp, at) in arrival) stamp: at};
    var line = <String>[];
    for (final (i, (stamp, frame)) in frames.indexed) {
      final at = await frame;
      if (at != null) seen.add(since(stamp, at.endUs));
      line.add(
        [
          heard[stamp],
          at?.beganUs,
          at?.endUs,
        ].map((t) => t == null ? '-' : _ms(since(stamp, t))).join('/'),
      );
      if (line.length == keys.length) {
        _say('RUN ${(i + 1) ~/ keys.length} | ${line.join(' | ')}');
        line = [];
      }
    }
    _say('| from the key to | keys | median ms | 95 of 100 ms | largest ms |');
    for (final (name, values) in [
      ('the app', came),
      ('the finished frame', seen),
    ]) {
      _say(
        values.isEmpty
            ? '| $name | 0 | not measured |'
            : '| $name | ${values.length} | ${_ms(percentile(values, .5))} | '
                  '${_ms(percentile(values, .95))} | '
                  '${_ms(percentile(values, 1))} |',
      );
    }
    _say(
      'the clocks make it at most ${_ms(_offsetErrorUs / 1000)} ms too long, '
      'never too short; '
      'this machine alone is ${_ms(percentile(idle, .95))} ms late; the '
      'graphics chip and the way to the glass are not in it; '
      '${stage.build} build',
    );
    _check(
      'every key was marked on the page',
      seen.length == frames.length,
      '${seen.length} of ${frames.length}',
    );
    _check(
      'every run ended with a result',
      results == runs,
      '$results of $runs',
    );
    _check(
      'key to finished frame',
      frames.isNotEmpty &&
          seen.length == frames.length &&
          percentile(seen, .95) <= PilotLimits.responseP95Ms,
      'virtual keyboard, ${stage.build} build',
    );
  }

  Future<void> _lost() async {
    final task = pilotSingleLine();
    final keys = [for (final n in task.schedule(stage.judge).notes) n.midi];
    _check(
      'the microphone could take this line',
      SingleKeyLine.of(task, task.schedule(stage.judge)) != null,
    );
    if (!_check('the page starts a run', await _startRun(task))) return;
    await _down(keys[0]);
    await _down(keys[1]);
    await _until(() => _marked(1), ms: 3000);
    await stage.unplug();
    _check(
      'the run ends and says why',
      await _until(() => onScreen('piano-failure') != null) &&
          onScreen('piano-result') == null,
    );
    _check(
      'both keys were let go',
      await _until(
        () =>
            _heard
                .map((h) => h.event)
                .whereType<MidiNoteOff>()
                .where((e) => e.cause == MidiReleaseCause.sourceLost)
                .length ==
            2,
      ),
    );
    await stage.wait(const Duration(milliseconds: 300));
    _check(
      'no other input is taken instead',
      await _reach(() => _start != null) && _start!.onPressed == null,
    );
    await stage.plug();
    if (!_check('keyboard found again', await _plays())) return;
    if (!_check('a new run starts', await _startRun(task))) return;
    for (final key in keys) {
      await _down(key);
      await stage.wait(const Duration(milliseconds: 40));
      await _up(key);
    }
    _check(
      'and gives a result',
      await _until(() => onScreen('piano-result') != null),
    );
  }

  Future<void> _pedal() async {
    List<MidiPedal> pedals() =>
        _heard.map((h) => h.event).whereType<MidiPedal>().toList();
    _heard.clear();
    // Twice down, twice up; 63 is up, 64 is down.
    final sent = <int>[];
    for (final value in [127, 64, 63, 0]) {
      sent.add((await _send(0xB0, 64, value)).stampUs);
      await stage.wait(const Duration(milliseconds: 20));
    }
    await _until(() => pedals().length >= 2, ms: 1000);
    await stage.wait(const Duration(milliseconds: 100));
    _check(
      'pedal down once at 127, up once at 63',
      pedals().length == 2 &&
          pedals().first.down &&
          !pedals().last.down &&
          (pedals().first.timeUs - sent[0]).abs() <= PilotLimits.stampUs &&
          (pedals().last.timeUs - sent[2]).abs() <= PilotLimits.stampUs,
      '${pedals().length} changes',
    );

    // A whole note, one second long. The key is let go after a quarter, the
    // pedal carries on.
    _heard.clear();
    final task = pilotTask(left: 'C3:w', bpm: 240);
    final down = await _down(48);
    await _send(0xB0, 64, 127);
    await stage.wait(const Duration(milliseconds: 250));
    final up = await _up(48);
    await stage.wait(const Duration(milliseconds: 750));
    final pedalUp = await _send(0xB0, 64, 0);
    await _until(() => _heard.length >= 4, ms: 1000);
    final heard = [for (final h in _heard) h.event];
    final note = stage
        .judge(
          input: task.input(
            presses: _presses(down.stampUs),
            bpm: 240,
            calibrated: true,
          ),
        )
        .notes
        .single;
    _say('| key held ms | pedal held on ms | judge: held ms | length |');
    _say(
      '| ${_ms((up.stampUs - down.stampUs) / 1000)} | '
      '${_ms((pedalUp.stampUs - up.stampUs) / 1000)} | '
      '${note.heldMs == null ? '-' : _ms(note.heldMs!)} | ${note.length?.name} |',
    );
    _check(
      'the pedal does not count as holding the key',
      heard.length == 4 &&
          heard[1] is MidiPedal &&
          heard[2] is MidiNoteOff &&
          heard[3] is MidiPedal &&
          note.length == KeyNoteLength.short &&
          (note.heldMs! - (up.stampUs - down.stampUs) / 1000).abs() <= 1,
    );

    _heard.clear();
    await _send(0xB0, 64, 127);
    await _until(() => pedals().isNotEmpty, ms: 1000);
    await stage.unplug();
    _check(
      'cable pulled: the pedal goes up',
      await _until(() => pedals().length == 2) &&
          pedals().last.cause == MidiReleaseCause.sourceLost,
    );
    await stage.plug();
    _check('keyboard found again', await _plays());
  }

  static const _rightKeys = [60, 62, 64, 65, 67],
      _leftKeys = [48, 50, 52, 53, 55];
  static const _rightNames = ['C4', 'D4', 'E4', 'F4', 'G4'];
  static const _leftNames = ['C3', 'D3', 'E3', 'F3', 'G3'];

  /// Half of the keys in each hand, spread evenly over a time.
  Future<void> _together() async {
    _say('| keys | wished ms | played ms | judge ms | judge: together |');
    var cells = 0, wrong = 0;
    final oneSided = <int>[];
    for (final count in [2, 4, 6, 8, 10]) {
      var inside = false, outside = false;
      final half = count ~/ 2;
      final task = pilotTask(
        right: '${_rightNames.take(half).join('/')}:w',
        left: '${_leftNames.take(half).join('/')}:w',
      );
      final keys = [
        for (var i = 0; i < half; i++) ...[_leftKeys[i], _rightKeys[i]],
      ];
      for (final wished in [0, 20, 40, 60, 75, 90, 120]) {
        final play = await _chord([
          for (final (i, key) in keys.indexed) (key, wished * i / (count - 1)),
        ]);
        final report = stage.judge(
          input: task.input(presses: _presses(play.first)),
        );
        final strike = report.strikes.single;
        final played = (play.last - play.first) / 1000;
        _say(
          '| $count | $wished | ${_ms(played)} | '
          '${strike.spreadMs == null ? '-' : _ms(strike.spreadMs!)} | '
          '${strike.together} |',
        );
        cells++;
        // Exactly at the border a rounding decides.
        final atBorder = (played - PilotLimits.togetherMs).abs() <= 1;
        if (!atBorder) {
          played < PilotLimits.togetherMs ? inside = true : outside = true;
        }
        if (strike.hits != count ||
            report.extra.isNotEmpty ||
            !atBorder &&
                strike.together != (played <= PilotLimits.togetherMs)) {
          wrong++;
        }
      }
      if (!inside || !outside) oneSided.add(count);
    }
    _check(
      'keys together: both sides of the limit were played',
      oneSided.isEmpty,
      oneSided.isEmpty ? '' : 'NOT MEASURED for ${oneSided.join(', ')} keys',
    );
    _check(
      'every key heard, together as by the rule',
      wrong == 0,
      '${cells - wrong} of $cells',
    );
  }

  /// Presses (key, ms after the first), then lets all go. The time stamps, in
  /// the order of the keys.
  Future<List<int>> _chord(List<(int, double)> keys) async {
    _heard.clear();
    final start = stage.clockUs;
    final stamps = <int>[];
    for (final (key, ms) in keys) {
      await _waitUntil(start + (ms * 1000).round());
      stamps.add((await _down(key)).stampUs);
    }
    await stage.wait(const Duration(milliseconds: 50));
    for (final (key, _) in keys) {
      await _up(key);
    }
    await _until(() => _heard.length >= 2 * keys.length, ms: 1000);
    return stamps;
  }

  Future<void> _late() async {
    final task = pilotTask(right: 'C4/E4/G4:w', left: 'C3/G3:w', bpm: 60);
    _say('| wished ms | left hand played ms | judge ms | left keys counted |');
    var wrong = 0;
    var justInside = false, justOutside = false;
    const lags = [40, 120, 200, 240, 300, 400];
    for (final lag in lags) {
      final play = await _chord([
        (60, 0),
        (64, 0),
        (67, 0),
        (48, lag.toDouble()),
        (55, lag.toDouble()),
      ]);
      final report = stage.judge(
        input: task.input(
          presses: _presses(play.first),
          bpm: 60,
          calibrated: true,
        ),
      );
      final strike = report.strikes.single;
      final late = [for (final s in play.skip(3)) (s - play.first) / 1000];
      final counted = report.notes
          .where((n) => n.leftHand && n.status == KeyNoteStatus.hit)
          .length;
      final should = late.where((ms) => ms <= PilotLimits.lateMs).length;
      final atBorder = late.any((ms) => (ms - PilotLimits.lateMs).abs() <= 1);
      final judged = strike.leftLagMs;
      if (!atBorder) {
        // Within 100 ms of the limit, both keys on the same side.
        bool near(double ms) => (ms - PilotLimits.lateMs).abs() <= 100;
        if (should == 2 && late.every(near)) justInside = true;
        if (should == 0 && late.every(near)) justOutside = true;
      }
      _say(
        '| $lag | ${_ms(late.first)} | ${judged == null ? '-' : _ms(judged)} | '
        '$counted of 2 |',
      );
      if (!atBorder &&
          (counted != should ||
              strike.hits != 3 + should ||
              report.extra.length != 2 - should ||
              should == 2 && (judged! - late.first).abs() > 1)) {
        wrong++;
      }
    }
    _check(
      'late hand: both sides of the limit were played',
      justInside && justOutside,
      justInside && justOutside ? '' : 'NOT MEASURED',
    );
    _check(
      'late hand as by the rule',
      wrong == 0,
      '${lags.length - wrong} of ${lags.length}',
    );
  }

  /// One lesson of the course for two hands, played three times by a clock.
  Future<void> _lesson() async {
    final task = pilotLesson();
    final notes = task.schedule(stage.judge).notes;
    final bpm = task.tempo!.target;
    final beatMs = 60000 / bpm;
    int key(int midi, double beat) =>
        notes.indexWhere((n) => n.midi == midi && n.startBeat == beat);
    final omitted = key(55, 4), bass = key(48, 8);
    _say(
      '| played | right keys | extra | together | lengths | on time | player '
      'off by at most ms |',
    );
    for (final (name, skip, short) in [
      ('as written', -1, -1),
      ('one key of a chord left out', omitted, -1),
      ('one bass let go early', -1, bass),
    ]) {
      final moves = <(double, bool, int)>[
        for (final (i, n) in notes.indexed)
          if (i != skip) ...[
            (n.startBeat, true, n.midi),
            (
              n.startBeat + (i == short ? n.holdBeats * .3 : n.holdBeats - .15),
              false,
              n.midi,
            ),
          ],
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      _heard.clear();
      final start = stage.clockUs + 200000;
      int? zero;
      var worst = .0;
      for (final (beat, down, key) in moves) {
        await _waitUntil(start + (beat * beatMs * 1000).round());
        final sent = await (down ? _down(key) : _up(key));
        zero ??= sent.stampUs;
        final off = (sent.stampUs - zero) / 1000 - beat * beatMs;
        if (off.abs() > worst) worst = off.abs();
      }
      await _until(() => _heard.length >= moves.length, ms: 1000);
      final r = stage.judge(
        input: task.input(
          presses: _presses(zero!),
          bpm: bpm.toDouble(),
          calibrated: true,
        ),
      );
      String share(Iterable<bool?> v) =>
          '${v.where((x) => x ?? false).length} of ${v.nonNulls.length}';
      _say(
        '| $name | ${share(r.notes.map((n) => n.status == KeyNoteStatus.hit))} '
        '| ${r.extra.length} | ${share(r.strikes.map((s) => s.together))} | '
        '${share(r.notes.map((n) => n.length == null ? null : n.length == KeyNoteLength.right))}'
        ' | ${share(r.notes.map((n) => n.onTime))} | ${_ms(worst)} |',
      );
      if (worst > PilotLimits.playerMs) {
        _check('$name: NOT MEASURED, player too late', false, 'run it again');
        continue;
      }
      _check(
        '$name: keys, lengths and together as played',
        r.extra.isEmpty &&
            r.strikes.every((s) => s.together ?? true) &&
            r.notes.indexed.every((e) {
              final (i, n) = e;
              if (i == skip) return n.status == KeyNoteStatus.missing;
              return n.status == KeyNoteStatus.hit &&
                  n.length ==
                      (i == short ? KeyNoteLength.short : KeyNoteLength.right);
            }),
      );
    }
  }
}
