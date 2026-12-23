// OST-158: the stage body is a Column whose one flexible child (the practice
// slot) takes what the fixed parts leave. At large text the fixed parts alone
// can be as tall as the screen: the slot got no height, the Column overflowed
// and Play could not be reached. [StageBodyFit] keeps the Column exactly as
// tall as the viewport when the slot still gets its share of it (so
// nothing changes at normal text) and otherwise makes the Column taller, so
// the enclosing scroll view scrolls instead of overflowing.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../design/ostinato_tokens.dart';

/// The share of the viewport the practice slot is never given less than.
const double minSlotFraction = 0.25;

/// Its share with large text (above 1.3x): the safety line and Play take most
/// of a quarter then, and one line of the exercise was left (O2-072).
const double largeTextSlotFraction = 0.85;

/// Text scaled above 1.3x.
bool stageLargeText(BuildContext context) {
  const size = OstinatoType.body;
  return MediaQuery.textScalerOf(context).scale(size) > size * 1.3 + 0.05;
}

/// Scrolls [child] (a Column with one flexible child) when it does not fit.
class StageBodyFit extends StatelessWidget {
  const StageBodyFit({required this.child, this.roomy = false, super.key});
  final Widget child;

  /// Gives the flexible child [largeTextSlotFraction] instead of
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
              // drag; the one of iOS would bounce and keep it.
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(physics: roomy ? const ClampingScrollPhysics() : null),
              child: _FitRender(
                viewport: box.maxHeight,
                minSlot:
                    box.maxHeight *
                    (roomy ? largeTextSlotFraction : minSlotFraction),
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
    required this.minSlot,
    required super.child,
  });
  final double viewport;
  final double minSlot;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFit(viewport, minSlot);

  @override
  void updateRenderObject(BuildContext context, _RenderFit renderObject) =>
      renderObject
        ..viewport = viewport
        ..minSlot = minSlot;
}

class _RenderFit extends RenderProxyBox {
  _RenderFit(this._viewport, this._minSlot);
  double _viewport;
  set viewport(double v) {
    if (v == _viewport) return;
    _viewport = v;
    markNeedsLayout();
  }

  double _minSlot;
  set minSlot(double v) {
    if (v == _minSlot) return;
    _minSlot = v;
    markNeedsLayout();
  }

  /// The flexible child's height, read from the Column's child offsets (a
  /// grandchild's size is not ours to read).
  double? _slotHeight() {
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
    return (end ?? column.size.height) - top!;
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
    c.layout(_box(width, _viewport), parentUsesSize: true);
    final slot = _slotHeight();
    if (slot != null && slot < _minSlot) {
      // Probe with a very tall box: the slot then gets all that the fixed
      // parts leave, which tells how tall the fixed parts are.
      const probe = 100000.0;
      c.layout(_box(width, probe), parentUsesSize: true);
      final fixed = probe - (_slotHeight() ?? 0);
      c.layout(
        _box(width, (fixed + _minSlot).clamp(_viewport, double.infinity)),
        parentUsesSize: true,
      );
    }
    size = c.size;
  }
}
