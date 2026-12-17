import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_translation_catalog.dart' show canonicalLanguageTag;
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../translation_review.dart';

/// YENI-27: shown under the language selector only while the language on
/// screen has no recorded native reader. Plain text, read in order.
class TranslationReviewNote extends StatelessWidget {
  const TranslationReviewNote({super.key});

  @override
  Widget build(BuildContext context) {
    final tag = canonicalLanguageTag(Localizations.maybeLocaleOf(context));
    if (!translationReviewPending(tag)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: Text(
        localized(
          context,
          'This translation has not been reviewed by a native speaker yet. '
              'If a sentence is unclear, the English text is the reference.',
          'Bu çeviriyi henüz ana dili bu dil olan biri gözden geçirmedi. '
              'Bir cümle anlaşılmazsa İngilizce metin esas alınır.',
        ),
        key: const Key('translation-review-note'),
        style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
      ),
    );
  }
}
