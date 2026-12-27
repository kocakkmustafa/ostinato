import 'dart:async';

import 'package:flutter/material.dart';

import '../account_connection.dart';
import '../crash_report/crash_report_restriction.dart';
import '../curriculum/v1_lesson.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../app_theme.dart';
import '../guitar_journey.dart' show GuitarText;
import '../ui_copy.dart';
import 'voice_age.dart';
import 'voice_copy.dart';
import 'voice_gate.dart';
import 'voice_rules.dart';
import 'voice_state.dart';
import 'voice_store.dart';

/// A lesson of the ear course that asks for singing (engine step `A5`).
///
/// The ear course is open in every build, so nothing here looks at
/// `ostinatoVoiceAvailable`: the age rule holds with the voice course closed.
bool isSungEarLesson(V1Lesson lesson) =>
    lesson.course == 'ear' && lesson.practice.engineSteps.contains('A5');

final _singingWords = RegExp(
  r'\b(sing(s|ing|er|ers)?|sang|sung|hum(s|med|ming)?|breath\w*|tight\w*|'
  r'comfortabl\w*|voices?|throat|syllable per|hold|your note|warm up|keep|'
  r'choose|land|lean|aim|strain\w*|push\w*|parts? \d)\b',
  caseSensitive: false,
);

/// Whether a line of a sung lesson asks for singing or tells how to sing. It
/// reads the English source, so it is the same in every language. A line too
/// many is hidden rather than one too few; a list of numbered parts goes as a
/// whole, or it would miss the one that also names singing.
bool speaksOfSinging(GuitarText line) => _singingWords.hasMatch(line.en);

/// The one yes/no question on age ([VoiceCopy.askAge]) in the ear course. The
/// answer is the voice course's own, in the same file: given in one course, it
/// counts in the other. Nothing of it is sent.
///
/// [allowed] is true only after a yes. Not answered, not loaded and not
/// readable all mean no singing.
final class EarSinging extends ChangeNotifier {
  EarSinging({
    required this.load,
    required this.update,
    required this.accountAdult,
    required this.restricted,
    this.accountWait = const Duration(seconds: 2),
  });

  /// The kept answer and the account of the person who is signed in now.
  factory EarSinging.of(AccountScope? account) {
    final store = VoiceStore(accountUserId: account?.currentUserId);
    return EarSinging(
      load: store.load,
      update: store.update,
      accountAdult: () => voiceAccountAdult(account?.connection),
      restricted: deviceIsRestricted,
    );
  }

  final Future<VoiceState> Function() load;
  final Future<VoiceState> Function(VoiceState Function(VoiceState now) change)
  update;
  final Future<bool?> Function() accountAdult;

  /// The device is held for a younger person ([deviceIsRestricted]).
  final Future<bool> Function() restricted;

  /// How long the question waits for the account: offline it may answer late.
  final Duration accountWait;

  VoiceState? _state;
  VoiceState? _beforeNo;
  bool? _account;
  bool _restricted = false;
  bool _disposed = false;
  Timer? _wait;

  /// The kept answer could not be read or written; singing stays closed.
  bool unreadable = false;

  bool? get _adult => switch (_state) {
    final state? when !unreadable => singingAdult(
      state,
      accountAdult: _restricted ? false : _account,
    ),
    _ => null,
  };

  bool get allowed => _adult ?? false;
  bool get underAge => _adult == false;

  /// The question was answered in this visit.
  bool get answered => _answered;
  bool _answered = false;

  /// The question is on the page: nobody has answered it, and the account has
  /// said nothing within [accountWait].
  bool get asks => _state != null && !unreadable && _adult == null && !_waits;
  bool _waits = false;

  /// "I tapped by mistake": only for a no given in this visit, and not over an
  /// age that the account has told meanwhile.
  bool get canUndo =>
      underAge && _beforeNo != null && _account == null && !_restricted;

  Future<void> start() async {
    _waits = true;
    try {
      _restricted = await restricted();
      _state = await load();
    } on Object {
      unreadable = true;
    }
    if (_disposed) return;
    _wait = Timer(accountWait, _askNow);
    notifyListeners();
    final account = await accountAdult();
    if (_disposed) return;
    _account = account;
    _askNow();
    final state = _state;
    if (account == null || state == null || unreadable) return;
    // A known age holds offline too, in both courses.
    if (state.younger == account || account && state.adult != true) {
      await _write(
        (s) => s.copyWith(adult: account ? true : null, younger: !account),
      );
    }
  }

  void _askNow() {
    _wait?.cancel();
    if (!_waits) return;
    _waits = false;
    notifyListeners();
  }

  Future<void> answer({required bool adult}) {
    _answered = true;
    _beforeNo = adult ? null : _state;
    return _write((s) => s.copyWith(adult: adult));
  }

  Future<void> undo() async {
    final before = _beforeNo;
    if (before == null || !canUndo) return;
    _beforeNo = null;
    await _write((now) => before.copyWith(younger: now.younger));
  }

  Future<void> _write(VoiceState Function(VoiceState) change) async {
    try {
      _state = await update(change);
    } on Object {
      // An answer that cannot be kept must not open singing.
      unreadable = true;
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _wait?.cancel();
    super.dispose();
  }
}

/// The question on the page of a sung ear lesson, or why nothing is sung here.
class EarAgeCard extends StatelessWidget {
  const EarAgeCard({super.key, required this.singing});

  final EarSinging singing;

  static bool shows(EarSinging singing) =>
      singing.asks || singing.underAge || singing.unreadable;

  @override
  Widget build(BuildContext context) {
    String text(UiCopy copy) => uiText(context, copy);
    const age = {'v0': kVoiceMinimumAge};
    final body = hankenText(size: OstinatoType.smallPlus, height: 1.45);
    Widget button(String key, UiCopy label, bool filled, VoidCallback act) {
      final child = Text(text(label), textAlign: TextAlign.center);
      void onTap() {
        // In large text the card is higher than the phone and gets lower with
        // the answer: without this its new text and the undo end up above the
        // visible part of the page.
        unawaited(
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          ),
        );
        act();
      }

      return Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.sm),
        child: SizedBox(
          width: double.infinity,
          child: filled
              ? FilledButton(key: Key(key), onPressed: onTap, child: child)
              : OutlinedButton(key: Key(key), onPressed: onTap, child: child),
        ),
      );
    }

    return GlassCard(
      key: const Key('ear-age'),
      padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: singing.unreadable
            ? [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    text(VoiceCopy.unreadable),
                    key: const Key('ear-age-unreadable'),
                    style: body,
                  ),
                ),
              ]
            : singing.underAge
            ? [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    uiText(context, VoiceCopy.underAge, values: age),
                    key: const Key('ear-age-under'),
                    style: body,
                  ),
                ),
                if (singing.canUndo)
                  button(
                    'ear-age-undo',
                    VoiceCopy.undo,
                    false,
                    () => unawaited(singing.undo()),
                  ),
              ]
            : [
                // It may come after the page, when the account says nothing.
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    uiText(context, VoiceCopy.askAge, values: age),
                    key: const Key('ear-age-question'),
                    style: body,
                  ),
                ),
                const SizedBox(height: OstinatoSpace.xs),
                Text(
                  text(VoiceCopy.ageKept),
                  style: hankenText(
                    size: OstinatoType.captionPlus,
                    color: OstinatoPalette.of(context).textMuted,
                    height: 1.4,
                  ),
                ),
                button(
                  'ear-age-yes',
                  VoiceCopy.yes,
                  true,
                  () => unawaited(singing.answer(adult: true)),
                ),
                button(
                  'ear-age-no',
                  VoiceCopy.no,
                  false,
                  () => unawaited(singing.answer(adult: false)),
                ),
              ],
      ),
    );
  }
}
