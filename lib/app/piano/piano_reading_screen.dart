import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../curriculum/v1_lesson.dart';
import '../midi/midi_bluetooth_port.dart';
import '../midi/midi_keyboard.dart';
import 'piano_line_maker.dart';
import 'piano_task.dart';
import 'piano_task_screen.dart';

/// O2-166: gives a reading lesson its lines one after another, each of them
/// new. A run that was stopped or broke off does not count; the next line is
/// new all the same. Nothing is saved and nothing is passed here: the person
/// ticks the lesson off.
class PianoReadingScreen extends StatefulWidget {
  const PianoReadingScreen({
    super.key,
    required this.lesson,
    this.keyboard,
    this.bluetooth,
    this.random,
    this.page,
  });

  /// A lesson with `practice.line`.
  final V1Lesson lesson;
  final MidiKeyboard? keyboard;
  final MidiBluetoothPort? bluetooth;
  final math.Random? random;

  /// The page of one line; a test puts its stand-ins in here.
  final PianoTaskScreen Function(Key key, PianoTask task, PianoReading reading)?
  page;

  @override
  State<PianoReadingScreen> createState() => _PianoReadingScreenState();
}

class _PianoReadingScreenState extends State<PianoReadingScreen> {
  late final math.Random _random = widget.random ?? math.Random();
  late PianoTask _task = _make();
  int _number = 1;
  int _made = 0;
  PianoInput? _input;
  int? _bpm;

  PianoTask _make() {
    final line = makePianoLine(widget.lesson.practice.line!, _random);
    return PianoTask.of(
      widget.lesson.forMadeLine(hands: line.hands, sequence: line.sequence),
      notation: line.notation,
    )!;
  }

  void _next({
    required bool played,
    required PianoInput? input,
    required int bpm,
  }) {
    if (played && _number == widget.lesson.practice.line!.lines) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      if (played) _number++;
      _made++;
      _input = input;
      _bpm = bpm;
      // The same line twice in a row would not be a new one.
      final last = _task.lesson.practice.sequence;
      for (var i = 0; i < 20; i++) {
        _task = _make();
        if (_task.lesson.practice.sequence != last) break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final key = ValueKey('piano-reading-$_made');
    final reading = PianoReading(
      number: _number,
      of: widget.lesson.practice.line!.lines,
      onNext: _next,
      input: _input,
      bpm: _bpm,
    );
    return widget.page?.call(key, _task, reading) ??
        PianoTaskScreen(
          key: key,
          task: _task,
          keyboard: widget.keyboard,
          bluetooth: widget.bluetooth,
          reading: reading,
        );
  }
}
