import 'dart:math' as math;

import 'pose_source.dart';

/// The limits of [LeanHintRule].
///
/// TRIAL VALUES from the 2.0 roadmap (§4.5), not measured on real people, not
/// teacher data and not a health measure. They stay trial values until real
/// cuts of adults are labelled against an expert's reference (O2-077). The
/// reference, "moved" and "worse" limits are this rule's own choice, on the
/// quiet side.
abstract final class LeanHintLimits {
  /// All four torso points must be at least this visible.
  static const double minVisibility = 0.8;

  /// The lean from the reference that may give the hint, and how long it has
  /// to last without a break.
  static const double hintDeg = 10;
  static const int hintAfterUs = 2 * 1000 * 1000;

  /// And this much further from upright than the reference itself.
  static const double worseDeg = 3;

  /// The learner has to come back under this before a second hint.
  static const double rearmDeg = 6;

  /// A hint that doubt took away sooner than this was hardly readable: it may
  /// come once more.
  static const int readableUs = 2 * 1000 * 1000;

  /// Frames further apart than this do not count as "without a break".
  static const int maxFrameGapUs = 500 * 1000;

  /// The reference: this long, this steady.
  static const int referenceUs = 3 * 1000 * 1000;
  static const double referenceSpreadDeg = 5;

  /// Hips this far (in torso lengths) from where they were, a line between the
  /// hips turned this much, or a torso this much longer or shorter: the phone
  /// moved, or it is someone else. A lean that takes the hips along this far
  /// counts as a move too and gives no hint: the quiet side.
  static const double movedHips = 0.15;
  static const double movedHipLineDeg = 8;
  static const double movedScale = 1.25;

  /// A move that lasts this long drops the reference.
  static const int movedAfterUs = 500 * 1000;
}

/// What the learner may be told after a frame.
enum LeanPhase {
  /// The torso is not clearly in view: no judgement at all.
  hidden,

  /// Taking the first comfortable, steady position as the reference.
  takingReference,

  /// Quiet, and no hint was given yet.
  watching,

  /// The one hint is due and stays while the lean lasts.
  hint,

  /// Quiet again after a hint.
  quietAfterHint,
}

/// One hint about leaning, compared with the learner's OWN first comfortable
/// position. Pure: time comes only from the frames.
///
/// In doubt it says nothing: a torso that is not clearly in view, a gap in the
/// frames, a phone that moved or a person who changed never gives a hint.
///
/// After a move there is a new reference, so a further lean from THAT position
/// may give a hint although the learner was never back at the first one.
///
/// And a hint that doubt took away before it could be read may come once more.
///
/// Named limits: the pose model reports one person, so a second person in the
/// picture is not seen as such. A phone that rolls 10° or more in place is
/// told from a lean by the line between the hips; seen from the side, or
/// nearly so, that line is too short to read, and such a roll can still look
/// like a lean.
final class LeanHintRule {
  final List<({int tUs, double tilt, TorsoView torso})> _taking = [];
  ({double tilt, TorsoView torso})? _reference;

  int? _lastUs;
  int? _leanSinceUs;
  int? _movedSinceUs;
  bool _armed = true;
  bool _showing = false;
  bool _given = false;
  bool _moving = false;
  bool _retried = false;
  int _shownSinceUs = 0;
  int _lastClearUs = 0;

  /// The reference tilt in degrees, or null while there is none.
  double? get referenceDeg => _reference?.tilt;

  /// The last frame did not fit the reference (phone or person moved).
  bool get moving => _moving;

  /// No frames came for a while: silence, whatever their clock says later.
  LeanPhase pause() {
    _breakOff();
    return _silent;
  }

  /// The camera was interrupted: silence and a new reference.
  void restart() {
    _reference = null;
    _taking.clear();
    _lastUs = null;
    _movedSinceUs = null;
    // The new reference is the learner's position by then: nothing to repeat.
    _armed = true;
    _retried = false;
    _quiet();
  }

  LeanPhase add(PoseFrame frame) {
    _moving = false;
    final last = _lastUs;
    _lastUs = frame.tUs;
    if (last != null &&
        (frame.tUs <= last ||
            frame.tUs - last > LeanHintLimits.maxFrameGapUs)) {
      _breakOff();
    }

    final tilt = frame.trunkTiltDeg;
    final torso = frame.torso;
    if (tilt == null ||
        !tilt.isFinite ||
        torso == null ||
        !(torso.minVisibility >= LeanHintLimits.minVisibility) ||
        !(torso.length > 0)) {
      _breakOff();
      return LeanPhase.hidden;
    }

    final reference = _reference;
    if (reference == null) return _take(frame.tUs, tilt, torso);

    if (_moved(reference.torso, torso)) {
      _moving = true;
      _doubt();
      final since = _movedSinceUs ??= frame.tUs;
      if (frame.tUs - since < LeanHintLimits.movedAfterUs) return _silent;
      restart();
      _lastUs = frame.tUs;
      return _take(frame.tUs, tilt, torso);
    }
    _movedSinceUs = null;

    final away = (tilt - reference.tilt).abs();
    // Only away from upright: sitting up straighter than at the start, or as
    // far to the other side, is no reason for "sit up".
    final worse = tilt.abs() > reference.tilt.abs() + LeanHintLimits.worseDeg;
    if (away < LeanHintLimits.rearmDeg) {
      _armed = true;
      _retried = false;
    }
    if (_showing) {
      if (worse && away >= LeanHintLimits.rearmDeg) {
        _lastClearUs = frame.tUs;
        return LeanPhase.hint;
      }
      _quiet();
      return _silent;
    }
    if (!worse || away < LeanHintLimits.hintDeg) {
      _leanSinceUs = null;
      return _silent;
    }
    final since = _leanSinceUs ??= frame.tUs;
    if (!_armed || frame.tUs - since < LeanHintLimits.hintAfterUs) {
      return _silent;
    }
    _armed = false;
    _given = true;
    _showing = true;
    _shownSinceUs = _lastClearUs = frame.tUs;
    return LeanPhase.hint;
  }

  LeanPhase get _silent =>
      _given ? LeanPhase.quietAfterHint : LeanPhase.watching;

  void _quiet() {
    _showing = false;
    _leanSinceUs = null;
  }

  /// Silence because of doubt, not because the learner sat up. A hint that was
  /// only a flash may come once more, after a new lasting lean.
  void _doubt() {
    if (_showing &&
        !_retried &&
        _lastClearUs - _shownSinceUs < LeanHintLimits.readableUs) {
      _armed = true;
      _retried = true;
    }
    _quiet();
  }

  /// Not continuous any more: the running lean, move and reference start over.
  void _breakOff() {
    _doubt();
    _movedSinceUs = null;
    _taking.clear();
  }

  LeanPhase _take(int tUs, double tilt, TorsoView torso) {
    if (_taking.isNotEmpty && _moved(_taking.first.torso, torso)) {
      _taking.clear();
    }
    _taking.add((tUs: tUs, tilt: tilt, torso: torso));
    while (_spread() > LeanHintLimits.referenceSpreadDeg) {
      _taking.removeAt(0);
    }
    if (tUs - _taking.first.tUs < LeanHintLimits.referenceUs) {
      return LeanPhase.takingReference;
    }
    // The line counts when most of the frames show it.
    final lines = _taking
        .map((f) => f.torso.hipLineDeg)
        .whereType<double>()
        .toList()
      ..sort();
    _reference = (
      tilt: _median((f) => f.tilt),
      torso: TorsoView(
        minVisibility: _median((f) => f.torso.minVisibility),
        hipX: _median((f) => f.torso.hipX),
        hipY: _median((f) => f.torso.hipY),
        length: _median((f) => f.torso.length),
        hipLineDeg:
            lines.length * 2 > _taking.length ? lines[lines.length ~/ 2] : null,
      ),
    );
    _taking.clear();
    return _silent;
  }

  double _spread() {
    var low = _taking.first.tilt;
    var high = low;
    for (final f in _taking) {
      low = math.min(low, f.tilt);
      high = math.max(high, f.tilt);
    }
    return high - low;
  }

  double _median(
    double Function(({int tUs, double tilt, TorsoView torso})) of,
  ) {
    final values = _taking.map(of).toList()..sort();
    return values[values.length ~/ 2];
  }

  static bool _moved(TorsoView from, TorsoView to) {
    final dx = to.hipX - from.hipX;
    final dy = to.hipY - from.hipY;
    final scale = to.length / from.length;
    final before = from.hipLineDeg;
    final now = to.hipLineDeg;
    if (before != null && now != null) {
      // A line has no direction: 89° and -89° are 2° apart.
      final turned = (now - before).abs();
      if (math.min(turned, 180 - turned) > LeanHintLimits.movedHipLineDeg) {
        return true;
      }
    }
    // Written so that a value that is not a number counts as moved.
    return !(math.sqrt(dx * dx + dy * dy) <=
            LeanHintLimits.movedHips * from.length &&
        scale <= LeanHintLimits.movedScale &&
        scale >= 1 / LeanHintLimits.movedScale);
  }
}
