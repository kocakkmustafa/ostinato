import 'package:flutter/widgets.dart';

import 'app_locale.dart';

/// Bilingual lesson text shared by the v1 curriculum (`v1_lesson.dart`).
final class GuitarText {
  const GuitarText(this.en, this.tr, {this.values = const {}});
  final String en;
  final String tr;
  final Map<String, Object?> values;

  String of(BuildContext context) =>
      localized(context, en, tr, values: values);

  factory GuitarText.fromJson(Map<String, dynamic> json) =>
      GuitarText(json['en'] as String, json['tr'] as String);
}
