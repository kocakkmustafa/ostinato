import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../piano/piano_copy.dart';
import '../piano/piano_task.dart' show beatsText;
import '../ui_copy.dart';
import 'piece.dart';
import 'piece_copy.dart';
import 'piece_library_screen.dart';
import 'piece_line.dart';
import 'piece_frame.dart';

const UiCopy _tempo = ('Tempo {v0} bpm', 'Tempo {v0} bpm');

/// One piece: who made it, how fast it goes and its notes, bar by bar.
class PieceScreen extends StatelessWidget {
  const PieceScreen({super.key, required this.piece});

  final Piece piece;

  @override
  Widget build(BuildContext context) {
    final composer = piece.proof?.composer ?? '';
    final lower = piece.lowerLine;
    final upperBars = pieceBars(piece.notes);
    final lowerBars = lower == null ? null : pieceBars(lower);
    return Scaffold(
      key: const Key('piece-page'),
      backgroundColor: OstinatoPalette.of(context).surface,
      body: PieceFrame(
        title: pieceTitle(context, piece),
        children: [
          Text(
            piece.kind == PieceKind.own
                ? uiText(context, PieceCopy.ownPiece)
                : composer.startsWith('Traditional')
                ? uiText(context, PieceCopy.traditional)
                : composer,
            key: const Key('piece-maker'),
            style: hankenText(),
          ),
          const SizedBox(height: OstinatoSpace.xs),
          Text(
            '${pieceCourseName(context, piece.course)} · '
            '${uiText(context, PieceFrame.level, values: {'v0': piece.level})} · '
            '${piece.meter} · '
            '${uiText(context, _tempo, values: {'v0': piece.tempo})}',
            style: hankenText(size: OstinatoType.caption),
          ),
          const SizedBox(height: OstinatoSpace.md),
          Text(
            uiText(context, PianoCopy.lengthsKey),
            style: hankenText(size: OstinatoType.caption),
          ),
          for (final (i, bar) in upperBars.indexed) ...[
            const SizedBox(height: OstinatoSpace.md),
            Text(
              piece.pickup && i == 0
                  ? uiText(context, PianoCopy.pickup)
                  : uiText(
                      context,
                      PianoCopy.bar,
                      values: {'v0': piece.pickup ? i : i + 1},
                    ),
              style: hankenText(
                size: OstinatoType.caption,
                weight: FontWeight.w600,
              ),
            ),
            if (lowerBars != null) ...[
              _line(context, bar, hand: PianoCopy.rightHand),
              if (i < lowerBars.length)
                _line(context, lowerBars[i], hand: PianoCopy.leftHand),
            ] else
              _line(context, bar),
          ],
        ],
      ),
    );
  }

  static String _name(BuildContext context, String? pitch) {
    if (pitch == null) return '–';
    final accidental = pitch.length == 3 ? (pitch[1] == '#' ? '♯' : '♭') : '';
    return '${localNoteName(context, pitch[0], accidental)}'
        '${pitch[pitch.length - 1]}';
  }

  static String _shown(BuildContext context, PieceNote note) {
    final name = _name(context, note.pitch);
    return note.beats == 1 ? name : '$name ${beatsText(note.beats)}';
  }

  static String _spoken(BuildContext context, PieceNote note) {
    final name = note.pitch == null
        ? uiText(context, PianoCopy.spokenRest)
        : _name(context, note.pitch);
    if (note.beats == 1) return name;
    final length = uiText(
      context,
      PianoCopy.spokenBeats,
      values: {'v0': beatsText(note.beats)},
    );
    return '$name, $length';
  }

  Widget _line(BuildContext context, List<PieceNote> bar, {UiCopy? hand}) {
    final label = hand == null ? '' : '${uiText(context, hand)}. ';
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hand != null)
            ExcludeSemantics(
              child: Text(
                uiText(context, hand),
                style: hankenText(size: OstinatoType.caption),
              ),
            ),
          // Music runs from left to right in every language.
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              [for (final n in bar) _shown(context, n)].join('   '),
              semanticsLabel:
                  '$label${[for (final n in bar) _spoken(context, n)].join('; ')}',
              style: hankenText(size: OstinatoType.bodyPlus),
            ),
          ),
        ],
      ),
    );
  }
}
