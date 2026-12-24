// OST-158: the stage body is a Column whose one flexible child (the practice
// slot) takes what the fixed parts leave. At large text the fixed parts alone
// can be as tall as the screen: the slot got no height, the Column overflowed
// and Play could not be reached. [StageBodyFit] keeps the Column exactly as
// tall as the viewport when the slot still gets its share of it (so
// nothing changes at normal text) and otherwise makes the Column taller, so
// the enclosing scroll view scrolls instead of overflowing.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../design/large_text.dart';

/// The share of the viewport the practice slot is never given less than.
const double minSlotFraction = 0.25;

/// Its share with large text (above 1.3x): the safety line and Play take most
/// of a quarter then, and one line of the exercise was left (O2-072). What
/// stands above the slot comes off, so that Play ends on the first screen.
const double largeTextSlotFraction = 0.85;

/// More height than this is not asked for: on a tall phone the buttons below
/// the slot stay on the first screen too.
const double largeTextSlotHeight = 560;

/// Text scaled above 1.3x.
bool stageLargeText(BuildContext context) => largeText(context);

/// Scrolls [child] (a Column with one flexible child) when it does not fit.
class StageBodyFit extends StatelessWidget {
  const StageBodyFit({required this.child, this.roomy = false, super.key});
  final Widget child;

  /// Gives the flexible child up to [largeTextSlotFraction] instead of
  /// [minSlotFraction].
  final bool roomy;

  /// A list inside [child] that is at its end passes the rest of the drag on
  /// to [outer], so a finger on the exercise also reaches what is below it.
  static bool _passOn(ScrollPosition outer, OverscrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    // A reversed list counts the other way round.
    final by = n.metrics.axisDirection == AxisDirection.up
        ? -n.overscroll
        : n.overscroll;
    final to = (outer.pixels + by).clamp(
      outer.minScrollExtent,
      outer.maxScrollExtent,
    );
    if (to != outer.pixels) outer.jumpTo(to);
    return false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      child: Builder(
        builder: (context) {
          final outer = Scrollable.of(context);
          return NotificationListener<OverscrollNotification>(
            onNotification: (n) => _passOn(outer.position, n),
            child: ScrollConfiguration(
              // Only a list that stops at its end reports the rest of the
              // drag; the one of iOS would bounce and keep it, the one of
              // Android would stretch the text meanwhile.
              behavior: ScrollConfiguration.of(context).copyWith(
                physics: roomy ? const ClampingScrollPhysics() : null,
                overscroll: !roomy,
              ),
              child: _FitRender(
                viewport: box.maxHeight,
                roomy: roomy,
                child: child,
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _FitRender extends SingleChildRenderObjectWidget {
  const _FitRender({
    required this.viewport,
    required this.roomy,
    required super.child,
  });
  final double viewport;
  final bool roomy;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFit(viewport, roomy);

  @override
  void updateRenderObject(BuildContext context, _RenderFit renderObject) =>
      renderObject
        ..viewport = viewport
        ..roomy = roomy;
}

class _RenderFit extends RenderProxyBox {
  _RenderFit(this._viewport, this._roomy);
  double _viewport;
  set viewport(double v) {
    if (v == _viewport) return;
    _viewport = v;
    markNeedsLayout();
  }

  bool _roomy;
  set roomy(bool v) {
    if (v == _roomy) return;
    _roomy = v;
    markNeedsLayout();
  }

  /// The flexible child's top and height, read from the Column's child offsets (a
  /// grandchild's size is not ours to read).
  (double, double)? _slot() {
    final column = child!;
    double? top;
    double? end;
    column.visitChildren((c) {
      final data = c.parentData;
      if (data is! BoxParentData) return;
      if (top != null && end == null) end = data.offset.dy;
      if (data is FlexParentData && (data.flex ?? 0) > 0) top = data.offset.dy;
    });
    if (top == null) return null;
    return (top!, (end ?? column.size.height) - top!);
  }

  /// Tight in width, only bounded in height: a tight box would make the Column
  /// a relayout boundary, and a notice appearing inside it would then
  /// re-lay it out without asking this object (the Column fills the bound).
  BoxConstraints _box(double width, double height) =>
      BoxConstraints(minWidth: width, maxWidth: width, maxHeight: height);

  @override
  void performLayout() {
    final c = child!;
    final width = constraints.maxWidth;
    var height = _viewport;
    c.layout(_box(width, height), parentUsesSize: true);
    var slot = _slot();
    // The fixed parts alone fill it: the box grows until the slot has a
    // height, in steps no larger than the share it gets in the end. A list in
    // the slot loses its place in a box that shows more of it than that.
    final step = math.max(_viewport * minSlotFraction, 40.0);
    while (slot != null && slot.$2 <= 0 && height < 100000) {
      height += step;
      c.layout(_box(width, height), parentUsesSize: true);
      slot = _slot();
    }
    if (slot case (final top, final room)) {
      final small = _viewport * minSlotFraction;
      final wanted = _roomy
          ? math.max(
              small,
              math.min(
                math.min(
                  _viewport * largeTextSlotFraction,
                  largeTextSlotHeight,
                ),
                _viewport - top,
              ),
            )
          : small;
      final fit = math.max(_viewport, height - room + wanted);
      if ((fit - height).abs() > precisionErrorTolerance) {
        height = fit;
        c.layout(_box(width, height), parentUsesSize: true);
      }
    }
    size = c.size;
  }
}
