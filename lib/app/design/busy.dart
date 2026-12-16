import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_locale.dart';
import 'ostinato_tokens.dart';

/// OST-101 (DEN-AE-15): hareket tercihine saygılı "meşgul" göstergeleri ve süre
/// yardımcısı. İşletim sistemi "hareketi azalt" (`disableAnimations`) derse
/// gösterge DÖNMEZ (durağan, anlamsal etiketli); aksi hâlde Flutter'ın kendi
/// belirsiz göstergesi çizilir. Süreli hareketler [motionDuration] ile sıfırlanır.

/// `disableAnimations` açıksa [Duration.zero], değilse [d].
Duration motionDuration(BuildContext context, Duration d) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

String _busyLabel(BuildContext context) =>
    localized(context, 'Loading…', 'Yükleniyor…');

/// Belirsiz dairesel ilerleme: kapalıyken dönen gösterge, `disableAnimations`
/// açıkken durağan yay + anlamsal "Yükleniyor…" etiketi.
class OstinatoBusy extends StatelessWidget {
  const OstinatoBusy({super.key, this.strokeWidth = 4.0});

  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    if (!MediaQuery.disableAnimationsOf(context)) {
      return CircularProgressIndicator(
        strokeWidth: strokeWidth,
        semanticsLabel: _busyLabel(context),
      );
    }
    return Semantics(
      label: _busyLabel(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        child: CustomPaint(
          painter: _StaticArcPainter(color: color, strokeWidth: strokeWidth),
        ),
      ),
    );
  }
}

class _StaticArcPainter extends CustomPainter {
  const _StaticArcPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 1.5,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StaticArcPainter old) =>
      old.color != color || old.strokeWidth != strokeWidth;
}

/// Belirsiz çubuk ilerleme: kapalıyken kayan gösterge, `disableAnimations`
/// açıkken durağan kısmi çubuk + anlamsal "Yükleniyor…" etiketi.
class OstinatoBusyBar extends StatelessWidget {
  const OstinatoBusyBar({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!MediaQuery.disableAnimationsOf(context)) {
      return LinearProgressIndicator(semanticsLabel: _busyLabel(context));
    }
    return Semantics(
      label: _busyLabel(context),
      child: SizedBox(
        height: OstinatoSpace.xs,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: .24),
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: .4,
              child: ColoredBox(
                color: scheme.primary,
                child: const SizedBox(height: OstinatoSpace.xs),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
