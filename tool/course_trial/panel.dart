import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/voice/voice_rules.dart';

import '../navigator.dart';

/// The line the desk script waits for.
const trialReady = 'OSTINATO_TRIAL {"k":"ready"}';

const _keyboard = MethodChannel('com.yulalab.ostinato/debug_virtual_keyboard');

/// Reads one course; a test gives the files of the repository.
typedef TrialCourse = Future<V1CourseCatalog> Function(String course);

Future<V1CourseCatalog> _packaged(String course) =>
    V1CourseCatalog.load(course: course);

/// Puts the small TRIAL button over every page of the app, once the app stands.
Future<void> showTrialPanel({
  Future<void> Function(Duration) wait = Future<void>.delayed,
  TrialCourse course = _packaged,
}) => showPanel(
  (stage) => TrialPanel(
    stage,
    lessonsName: 'Voice and piano lessons',
    lessons: (_) => TrialLessons(course),
    keyboard: true,
  ),
  ready: trialReady,
  wait: wait,
);

/// Any such button; [ready] is the line the desk script waits for.
Future<void> showPanel(
  Widget Function(NavigatorState stage) panel, {
  required String ready,
  Future<void> Function(Duration) wait = Future<void>.delayed,
}) async {
  final stage = await appNavigator(wait: wait);
  stage.overlay!.insert(OverlayEntry(builder: (_) => panel(stage)));
  debugPrintSynchronously(ready);
}

class TrialPanel extends StatefulWidget {
  const TrialPanel(
    this.navigator, {
    super.key,
    required this.lessonsName,
    required this.lessons,
    this.keyboard = false,
  });

  final NavigatorState navigator;
  final String lessonsName;
  final WidgetBuilder lessons;

  /// With the virtual piano keyboard.
  final bool keyboard;

  @override
  State<TrialPanel> createState() => _TrialPanelState();
}

class _TrialPanelState extends State<TrialPanel> {
  static const _keys = [
    (60, 'C4'),
    (62, 'D4'),
    (64, 'E4'),
    (65, 'F4'),
    (67, 'G4'),
    (69, 'A4'),
    (71, 'B4'),
    (72, 'C5'),
  ];

  Offset _at = const Offset(8, 120);
  bool _open = false;
  bool _hidden = false;
  bool _plugged = false;
  String _said = '';
  Timer? _back;

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  void _lessons() {
    setState(() => _open = false);
    unawaited(
      widget.navigator.push<void>(MaterialPageRoute(builder: widget.lessons)),
    );
  }

  /// For clean pictures.
  void _hide() {
    setState(() {
      _hidden = true;
      _open = false;
    });
    _back = Timer(const Duration(seconds: 20), () {
      setState(() => _hidden = false);
    });
  }

  Future<void> _native(Future<String> Function() call) async {
    String said;
    try {
      said = await call();
    } on PlatformException catch (e) {
      said = 'refused: ${e.message}';
    } on MissingPluginException {
      said = 'only in a debug build';
    }
    if (mounted) setState(() => _said = said);
  }

  Future<void> _plug() => _native(() async {
    await _keyboard.invokeMethod<void>(_plugged ? 'unplug' : 'plug');
    _plugged = !_plugged;
    return _plugged ? 'keyboard in' : 'keyboard out';
  });

  Future<void> _press(int key) => _native(() async {
    await _send(0x90, key, 80);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await _send(0x80, key, 0);
    return '$key played';
  });

  Future<void> _send(int status, int key, int value) =>
      _keyboard.invokeMethod<int>('send', {
        'bytes': Uint8List.fromList([status, key, value]),
      });

  Widget _button(String key, String text, VoidCallback onPressed) => TextButton(
    key: Key(key),
    style: TextButton.styleFrom(
      foregroundColor: Colors.white,
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    onPressed: onPressed,
    child: Text(text),
  );

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    return Positioned(
      left: _at.dx,
      top: _at.dy,
      child: Material(
        color: const Color(0xEE7A1F5C),
        borderRadius: BorderRadius.circular(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onPanUpdate: (d) => setState(() => _at += d.delta),
              child: _button(
                'trial-panel',
                'TRIAL',
                () => setState(() => _open = !_open),
              ),
            ),
            if (_open) ...[
              _button('trial-lessons', widget.lessonsName, _lessons),
              if (widget.keyboard)
                _button(
                  'trial-keyboard',
                  _plugged ? 'Keyboard out' : 'Keyboard in',
                  _plug,
                ),
              if (_plugged)
                SizedBox(
                  width: 240,
                  child: Wrap(
                    children: [
                      for (final (key, name) in _keys)
                        _button('trial-key-$key', name, () => _press(key)),
                    ],
                  ),
                ),
              _button('trial-hide', 'Hide for 20 seconds', _hide),
              if (_said.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    _said,
                    key: const Key('trial-said'),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Every lesson of both closed courses, without locks.
class TrialLessons extends StatefulWidget {
  const TrialLessons(this.course, {super.key});

  final TrialCourse course;

  @override
  State<TrialLessons> createState() => _TrialLessonsState();
}

class _TrialLessonsState extends State<TrialLessons> {
  late final Future<List<V1CourseLesson>> _lessons = _load();
  late final V1LessonCheckStore _checks = V1LessonCheckStore(
    accountUserId: AccountScope.maybeOf(context)?.currentUserId,
  );
  Set<String> _passed = const {};

  Future<List<V1CourseLesson>> _load() async => [
    for (final course in const ['voc', 'pno'])
      ...(await widget.course(course)).lessons,
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_read());
  }

  Future<void> _read() async {
    final checks = await _checks.load();
    if (mounted) setState(() => _passed = checks.keys.toSet());
  }

  Future<void> _openLesson(V1CourseLesson lesson) async {
    final existing = (await _checks.load())[lesson.id];
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => V1LessonReaderScreen(
          lesson: lesson,
          checks: _checks,
          existing: existing,
        ),
      ),
    );
    await _read();
  }

  Future<void> _signals() async {
    await _checks.record(kVoiceBeforeFirstHum, V1CheckEvidence.drillPass);
    await _read();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('TRIAL: closed courses')),
    body: FutureBuilder(
      future: _lessons,
      builder: (context, loaded) {
        if (loaded.hasError) return Text('${loaded.error}');
        final lessons = loaded.data;
        if (lessons == null) return const SizedBox.shrink();
        if (lessons.isEmpty) {
          return const Text(
            'The lessons are not in this package: build it with desk.py trial.',
            key: Key('trial-empty'),
          );
        }
        return ListView.builder(
          itemCount: lessons.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              final done = _passed.contains(kVoiceBeforeFirstHum);
              return ListTile(
                key: const Key('trial-signals'),
                title: Text(
                  done
                      ? 'The lesson about stop signals counts as passed'
                      : 'Count the lesson about stop signals as passed',
                ),
                onTap: done ? null : _signals,
              );
            }
            final lesson = lessons[i - 1];
            return ListTile(
              key: Key('trial-${lesson.id}'),
              title: Text(lesson.id),
              subtitle: Text(lesson.lesson.title.of(context)),
              trailing: _passed.contains(lesson.id)
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => _openLesson(lesson),
            );
          },
        );
      },
    ),
  );
}
