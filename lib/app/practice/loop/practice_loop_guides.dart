import '../../stage/ghost_policy.dart' show GhostItem, GhostLevel, GhostPolicy;
import 'ghost_screen.dart';
import 'practice_score.dart';

/// Which guides the practice screen draws now, from the stage's help level and
/// the player's ghost switch. Pure; nothing is stored or counted here.
class PracticeGuideView {
  const PracticeGuideView({
    required this.level,
    required this.ghostScreenOn,
    required this.ghost,
    required this.score,
    required this.previewing,
  });

  /// The stage's chosen help level (null = off).
  final GhostLevel? level;

  /// The player turned the fading guides on (plain practice only).
  final bool ghostScreenOn;
  final GhostState ghost;
  final PracticeScore score;
  final bool previewing;

  /// The guides drawn now: all of them unless the ghost screen is on.
  Set<Guide> get guides {
    if (ghostScreenOn) return GhostScreenPolicy.visible(ghost);
    final level = this.level;
    // Rhythm-only lines never enter the Ghost (ADR 2026-11-12).
    if (level == null || score.isRhythmOnly) return Set.of(Guide.values);
    final items = GhostPolicy.itemsFor(level);
    return <Guide>{
      Guide.referenceAudio,
      if (items.contains(GhostItem.notation) || items.contains(GhostItem.tab))
        Guide.notation,
      if (items.contains(GhostItem.beat)) Guide.beatVisual,
    };
  }

  /// The stage's help level hides the line (no "Show guides" switch exists
  /// there, so the older hidden-line text would promise something absent).
  bool get stepHidesLine =>
      level != null &&
      !score.isRhythmOnly &&
      !ghostScreenOn &&
      !previewing &&
      !guides.contains(Guide.notation);

  /// OST-UX-05g3: the Learning step's note-name label above each mark.
  bool get showNoteNames =>
      level == GhostLevel.learn && !score.isRhythmOnly && !ghostScreenOn;

  /// OST-UX-05g3: Recalling shows the hidden line for a fixed 3 s after Start.
  bool get previewWanted =>
      level == GhostLevel.recall && !score.isRhythmOnly && !ghostScreenOn;
}
