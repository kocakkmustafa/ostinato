/// YENI-27: review state of each app language, kept in code (no network call,
/// no stored file).
///
/// English and Turkish are the source languages. The other twelve were
/// translated in-house and no native reader is recorded for them yet, so the
/// app shows a note in Settings while one of them is on screen.
///
/// How a language leaves the pending list: a named native reader and a date are
/// written in `docs/l10n/NATIVE-REVIEW-EXCEPTION.md`, then this table changes
/// by one line (`reviewPending` becomes `nativeReviewed`).
library;

import 'app_translation_catalog.dart' show supportedLanguageTags;

enum TranslationReviewState { source, nativeReviewed, reviewPending }

const translationReviewStates = <String, TranslationReviewState>{
  'tr': TranslationReviewState.source,
  'en': TranslationReviewState.source,
  'es-419': TranslationReviewState.reviewPending,
  'pt-BR': TranslationReviewState.reviewPending,
  'de': TranslationReviewState.reviewPending,
  'fr': TranslationReviewState.reviewPending,
  'ja': TranslationReviewState.reviewPending,
  'ar': TranslationReviewState.reviewPending,
  'it': TranslationReviewState.reviewPending,
  'ko': TranslationReviewState.reviewPending,
  'id': TranslationReviewState.reviewPending,
  'pl': TranslationReviewState.reviewPending,
  'hi': TranslationReviewState.reviewPending,
  'zh-Hans': TranslationReviewState.reviewPending,
};

/// True when [languageTag] is a supported language with no recorded native
/// reader. An unknown tag answers false (the app shows English there anyway).
bool translationReviewPending(String languageTag) =>
    supportedLanguageTags.contains(languageTag) &&
    translationReviewStates[languageTag] ==
        TranslationReviewState.reviewPending;
