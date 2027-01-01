import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../account_connection.dart';
import '../app_locale.dart';
import '../app_theme.dart';
import '../curriculum/v1_lesson.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../practice/loop/result_layer_copy.dart';
import '../ui_copy.dart';
import 'voice_copy.dart';
import 'voice_parts.dart';
import 'voice_parts_copy.dart';
import 'voice_session.dart' show VoiceOutcome;
import 'voice_state.dart';
import 'voice_store.dart';
import 'voice_task.dart';
import 'voice_task_screen.dart';

/// The parts of a level test or checkpoint (O2-158). Every part opens the
/// ordinary voice screen; a passed one is kept in [VoiceState.parts]. Pops
/// [VoiceOutcome.sung] once all of them are. A part can also be left without
/// singing; once none is open and one was left so, it pops
/// [VoiceOutcome.withoutSinging].
class VoicePartsScreen extends StatefulWidget {
  const VoicePartsScreen({
    super.key,
    required this.lesson,
    required this.stopSignalsPassed,
    this.update,
    this.loadPiece,
    this.openPart,
  });

  final V1Lesson lesson;
  final bool stopSignalsPassed;

  /// Tests bring their own state, lessons and voice screen.
  final Future<VoiceState> Function(VoiceState Function(VoiceState now) change)?
  update;
  final Future<V1Lesson> Function(String id)? loadPiece;
  final Future<VoiceOutcome?> Function(BuildContext context, VoiceTask task)?
  openPart;

  @override
  State<VoicePartsScreen> createState() => _VoicePartsScreenState();
}

class _VoicePartsScreenState extends State<VoicePartsScreen> {
  late final List<VoiceTestPart> _parts = VoiceTestPart.of(widget.lesson.id);
  late final _update =
      widget.update ??
      VoiceStore(
        accountUserId: AccountScope.maybeOf(context)?.currentUserId,
      ).update;

  VoiceState? _state;
  bool _unreadable = false;
  bool _busy = false;

  /// The tunes of the pools, by lesson.
  final Map<String, V1Lesson> _pieces = {};

  Set<String> get _kept => _state?.partsOf(widget.lesson.id) ?? const {};

  /// Two parts of one test ask for two different pieces.
  bool _sung(String id) => _kept.any((k) => k.endsWith('=$id'));
  bool get _all => _parts.every((p) => _kept.contains(p.key));

  /// Kept beside the passed parts, under a name of its own: never a pass.
  static String _withoutKey(VoiceTestPart p) => '${p.key}~without';
  bool _leftOut(VoiceTestPart p) =>
      !_kept.contains(p.key) && _kept.contains(_withoutKey(p));
  bool get _noneOpen =>
      _parts.every((p) => _kept.contains(p.key) || _leftOut(p));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null && !_unreadable && !_busy) {
      _busy = true;
      unawaited(_load());
    }
  }

  Future<V1Lesson> _piece(String id) async {
    final load = widget.loadPiece;
    if (load != null) return load(id);
    final data = await DefaultAssetBundle.of(
      context,
    ).load('content/v1/voc/$id.json');
    return V1Lesson.decode(Uint8List.sublistView(data));
  }

  Future<void> _load() async {
    for (final id in {for (final p in _parts) ...p.pool}) {
      try {
        final piece = await _piece(id);
        if (!mounted) return;
        _pieces[id] = piece;
      } on Object {
        // Without this tune the others can still be chosen.
        if (!mounted) return;
      }
    }
    await _change((s) => s);
  }

  Future<void> _change(VoiceState Function(VoiceState) change) async {
    try {
      _state = await _update(change);
      _unreadable = false;
    } on Object {
      _unreadable = true;
    }
    _busy = false;
    if (mounted) setState(() {});
  }

  Future<void> _open(VoiceTestPart part, [V1Lesson? piece]) async {
    if (_busy) return;
    setState(() => _busy = true);
    final task = part.task(widget.lesson, _state!, piece: piece);
    final open = widget.openPart;
    final outcome = open != null
        ? await open(context, task)
        : await Navigator.of(context).push<VoiceOutcome>(
            MaterialPageRoute(
              builder: (_) => VoiceTaskScreen(
                task: task,
                stopSignalsPassed: widget.stopSignalsPassed,
              ),
            ),
          );
    if (!mounted) return;
    if (outcome == VoiceOutcome.withoutSinging) {
      // Only this part; the others stay open.
      await _change((s) => s.partKept(widget.lesson.id, _withoutKey(part)));
      // Where it cannot be kept, the whole lesson goes on without singing, so
      // that it can still be finished.
      if (mounted && (_unreadable || _noneOpen && !_all)) {
        Navigator.of(context).pop(outcome);
      }
      return;
    }
    await _change((s) => s);
  }

  String _t(UiCopy copy, [Map<String, Object?> values = const {}]) =>
      uiText(context, copy, values: values);

  Widget _p(String text, {Key? key, TextStyle? style, bool live = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.sm),
        child: Semantics(
          liveRegion: live,
          child: Text(
            text,
            key: key,
            style:
                style ?? hankenText(size: OstinatoType.smallPlus, height: 1.45),
          ),
        ),
      );

  Widget _button(
    String key,
    String label,
    VoidCallback? onPressed, {
    bool main = false,
    String? semantics,
  }) {
    final text = Text(
      label,
      textAlign: TextAlign.center,
      semanticsLabel: semantics,
    );
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: SizedBox(
        width: double.infinity,
        child: main
            ? FilledButton(key: Key(key), onPressed: onPressed, child: text)
            : OutlinedButton(key: Key(key), onPressed: onPressed, child: text),
      ),
    );
  }

  List<Widget> _part(VoiceTestPart part) {
    final kept = _kept.contains(part.key);
    final muted = hankenText(
      size: OstinatoType.captionPlus,
      color: OstinatoPalette.of(context).textMuted,
      height: 1.4,
    );
    final title = _t(VoicePartsCopy.partOf, {
      'v0': part.number,
      'v1': _t(part.title),
    });
    return [
      const SizedBox(height: OstinatoSpace.lg),
      Semantics(
        header: true,
        child: _p(
          title,
          style: hankenText(
            size: OstinatoType.smallPlus,
            weight: FontWeight.w600,
          ),
        ),
      ),
      _p(
        _t(
          !kept
              ? VoicePartsCopy.statusOpen
              : _kept.contains('${part.key}$kVoiceOwnWord')
              ? VoicePartsCopy.statusOwnWord
              : VoicePartsCopy.statusKept,
        ),
        key: Key('voice-part-${part.key}-${kept ? 'kept' : 'open'}'),
        style: muted,
      ),
      if (_leftOut(part))
        _p(
          _t(ResultLayerCopy.notMeasured),
          key: Key('voice-part-${part.key}-without'),
          style: muted,
        ),
      if (!kept)
        if (part.pool.isEmpty)
          _button(
            'voice-part-${part.key}',
            _t(VoicePartsCopy.openPart),
            _busy ? null : () => unawaited(_open(part)),
            semantics: '${_t(VoicePartsCopy.openPart)}: $title',
          )
        else ...[
          if (part.pool.length > 1) _p(_t(VoicePartsCopy.choose), style: muted),
          for (final id in part.pool)
            if (_pieces[id] case final piece? when !_sung(id))
              _button(
                'voice-part-${part.key}-$id',
                piece.title.of(context),
                _busy ? null : () => unawaited(_open(part, piece)),
              ),
        ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: OstinatoPalette.of(context).surface,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          OstinatoSpace.lg,
          OstinatoSpace.smPlus,
          OstinatoSpace.lg,
          OstinatoSpace.xxlMinus,
        ),
        children: [
          TextRow(
            children: [
              GlassIconButton(
                icon: '‹',
                semanticLabel: localized(context, 'Back', 'Geri'),
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: OstinatoSpace.md),
              Expanded(
                child: Text(
                  widget.lesson.title.of(context),
                  style: hankenText(
                    size: OstinatoType.titlePlus,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (_unreadable)
            _p(_t(VoiceCopy.unreadable), key: const Key('voice-unreadable'))
          else if (_state != null) ...[
            _p(_t(VoicePartsCopy.intro)),
            for (final part in _parts) ..._part(part),
            if (_all)
              _p(
                _t(
                  _kept.any((k) => k.endsWith(kVoiceOwnWord))
                      ? VoicePartsCopy.allDone
                      : VoicePartsCopy.allKept,
                ),
                key: const Key('voice-parts-all'),
                live: true,
              ),
            if (_noneOpen)
              _button(
                'voice-parts-done',
                localized(context, 'Done', 'Bitti'),
                () => Navigator.of(
                  context,
                ).pop(_all ? VoiceOutcome.sung : VoiceOutcome.withoutSinging),
                main: true,
              ),
            if (_kept.isNotEmpty)
              _button(
                'voice-parts-again',
                _t(VoicePartsCopy.startOver),
                _busy
                    ? null
                    : () => unawaited(
                        _change((s) => s.partsCleared(widget.lesson.id)),
                      ),
              ),
          ],
        ],
      ),
    ),
  );
}
