// OST-100 (DEN-AE-16): `labeledTapTargetGuideline` yalnız `tap`/`longPress`
// eylemli düğümlere bakar; Slider, RangeSlider, Switch, onay kutusu gibi
// ayarlanabilir/aç-kapa kontrolleri görmez (DEN-AE-16). Bu kılavuz onları da
// etiket ister: `increase`/`decrease` eylemi, `isSlider`, aç-kapa ya da onay
// durumu taşıyan görünür her düğüm boş olmayan `label` (ya da `tooltip`)
// taşımalıdır.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Etiketsiz ayarlanabilir/aç-kapa kontrol bulur.
const AccessibilityGuideline labeledControlGuideline =
    _LabeledControlGuideline();

class _LabeledControlGuideline extends AccessibilityGuideline {
  const _LabeledControlGuideline();

  @override
  String get description =>
      'Slider, range slider, switch and checkbox controls should have a name';

  @override
  FutureOr<Evaluation> evaluate(WidgetTester tester) {
    var result = const Evaluation.pass();
    for (final RenderView view in tester.binding.renderViews) {
      result += _traverse(view.owner!.semanticsOwner!.rootSemanticsNode!);
    }
    return result;
  }

  Evaluation _traverse(SemanticsNode node) {
    var result = const Evaluation.pass();
    node.visitChildren((SemanticsNode child) {
      result += _traverse(child);
      return true;
    });
    if (node.isMergedIntoParent ||
        node.isInvisible ||
        node.flagsCollection.isHidden ||
        node.flagsCollection.isTextField) {
      return result;
    }
    final SemanticsData data = node.getSemanticsData();
    final flags = data.flagsCollection;
    final bool control =
        data.hasAction(ui.SemanticsAction.increase) ||
        data.hasAction(ui.SemanticsAction.decrease) ||
        flags.isSlider ||
        flags.isToggled != ui.Tristate.none ||
        flags.isChecked != ui.CheckedState.none;
    if (!control) return result;
    // Ad `label`/`tooltip`te ya da (RangeSlider başparmağı gibi her biri ayrı
    // düğüm olan kontrollerde, bkz. DEN-AE-11) harf içeren `value`dadır;
    // yalnız sayı/yüzde ("50%") ad sayılmaz.
    final bool named =
        data.label.trim().isNotEmpty ||
        data.tooltip.trim().isNotEmpty ||
        RegExp(r'\p{L}', unicode: true).hasMatch(data.value);
    if (!named) {
      result += Evaluation.fail(
        '$node: expected slider/switch/checkbox node to have a semantic '
        'name (label or lettered value), but none was found.',
      );
    }
    return result;
  }
}
