import 'dart:async' show TimeoutException;
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'app_message_id.dart';
import 'app_message_ids.dart';
import 'bidi_notation.dart';

const supportedLanguageTags = <String>[
  'tr',
  'en',
  'es-419',
  'pt-BR',
  'de',
  'fr',
  'ja',
  'ar',
  'it',
  'ko',
  'id',
  'pl',
  'hi',
  'zh-Hans',
];

const ostinatoSupportedLocales = <Locale>[
  Locale('tr'),
  Locale('en'),
  Locale('es', '419'),
  Locale('pt', 'BR'),
  Locale('de'),
  Locale('fr'),
  Locale('ja'),
  Locale('ar'),
  Locale('it'),
  Locale('ko'),
  Locale('id'),
  Locale('pl'),
  Locale('hi'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
];

Locale localeForLanguageTag(String tag) {
  if (!supportedLanguageTags.contains(tag)) {
    throw ArgumentError.value(tag, 'tag', 'Unsupported app language');
  }
  if (tag == 'zh-Hans') {
    return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans');
  }
  final parts = tag.split('-');
  return Locale(parts.first, parts.length == 2 ? parts.last : null);
}

String canonicalLanguageTag(Locale? locale) {
  final language = locale?.languageCode;
  if (language == 'es') return 'es-419';
  if (language == 'pt') return 'pt-BR';
  if (language == 'zh') return _supportsChinese(locale!) ? 'zh-Hans' : 'en';
  return supportedLanguageTags.contains(language) ? language! : 'en';
}

bool _supportsChinese(Locale locale) =>
    locale.scriptCode == 'Hans' ||
    (locale.scriptCode == null &&
        !const {'TW', 'HK', 'MO'}.contains(locale.countryCode));

bool _supportsAppLocale(Locale locale) =>
    (locale.languageCode != 'zh' || _supportsChinese(locale)) &&
    ostinatoSupportedLocales.any(
      (supported) => supported.languageCode == locale.languageCode,
    );

/// Intl 0.20.3 has Chinese number/plural data under zh, not zh_Hans.
String intlLocaleName(Locale locale) {
  final tag = canonicalLanguageTag(locale);
  return tag == 'zh-Hans' ? 'zh' : tag.replaceAll('-', '_');
}

Locale resolveAppLocales(List<Locale>? preferred, Iterable<Locale> _) {
  for (final locale in preferred ?? const <Locale>[]) {
    if (_supportsAppLocale(locale)) {
      return localeForLanguageTag(canonicalLanguageTag(locale));
    }
  }
  return const Locale('en');
}

/// A measurement with explicit display precision. Store-provided prices are
/// already localized and must never pass through this formatter.
final class AppDecimal {
  const AppDecimal(this.value, this.fractionDigits)
    : assert(fractionDigits >= 0 && fractionDigits <= 20);
  final num value;
  final int fractionDigits;
}

final _messagePlaceholder = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');

Map<String, int> _placeholderCounts(String source) {
  final counts = <String, int>{};
  for (final match in _messagePlaceholder.allMatches(source)) {
    counts.update(match.group(1)!, (n) => n + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// OST-102 (DEN-AE-06): a damaged catalog still falls back to the source text,
/// but the failure is counted and logged. Only the language tag and a fixed
/// code are kept: never catalog content or exception text.
abstract final class AppCatalogLoadDiagnostics {
  static final _failures = <String, int>{};
  static final _lastCodes = <String, String>{};

  static int get failureCount => _failures.values.fold(0, (a, b) => a + b);
  static Map<String, int> get failuresByTag => Map.unmodifiable(_failures);
  static Map<String, String> get lastCodeByTag => Map.unmodifiable(_lastCodes);

  static void _record(String tag, String code) {
    _failures.update(tag, (n) => n + 1, ifAbsent: () => 1);
    _lastCodes[tag] = code;
    debugPrint('catalog_load: $tag $code');
  }

  @visibleForTesting
  static void resetForTest() {
    _failures.clear();
    _lastCodes.clear();
  }
}

/// Presentation-only translations. Canonical course bytes, content revisions
/// and learner-progress keys are independent of the chosen language.
final class AppTranslations {
  const AppTranslations(this.locale, this.messages, [this.courseMessages]);

  final Locale locale;
  final Map<String, Object> messages;

  /// YENİ-13: per-course catalogs (`assets/l10n/<tag>.<course>.json`) merged in
  /// lazily when a course opens; null for fixtures that never open one.
  final Map<String, Object>? courseMessages;

  /// The package carries the first signs of an id (`tool/l10n_compact`), the
  /// files of the repository the whole one: both are found.
  static const _packedIdLength = 12;
  static String _packed(String id) => id.substring(0, _packedIdLength);
  static Object? _find(Map<String, Object>? messages, String id) =>
      messages?[id] ?? messages?[_packed(id)];

  /// The ids with a contract of their own, by their packed form. Every plural
  /// has a placeholder (`test/l10n_packed_catalog_test.dart`).
  static final Map<String, String> _contractIds = {
    for (final id in appMessagePlaceholders.keys) _packed(id): id,
  };
  static Iterable<MapEntry<String, dynamic>> _wholeIds(
    Map<String, dynamic> messages,
  ) => messages.entries.map(
    (e) => MapEntry(_contractIds[e.key] ?? e.key, e.value),
  );

  factory AppTranslations.fromJson(Locale locale, Object? value) {
    if (value is! Map<String, dynamic> ||
        value['schemaVersion'] != 1 ||
        value['locale'] != canonicalLanguageTag(locale) ||
        value['messages'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid app translation catalog');
    }
    final messages = <String, Object>{};
    for (final entry in _wholeIds(value['messages'])) {
      final message = entry.value;
      if (message is String &&
          message.trim().isNotEmpty &&
          !appMessagePluralSources.containsKey(entry.key)) {
        messages[entry.key] = message;
      } else if (message is Map<String, dynamic> &&
          message['other'] is String &&
          message.values.every((v) => v is String && v.trim().isNotEmpty) &&
          message.keys.every(
            const {'zero', 'one', 'two', 'few', 'many', 'other'}.contains,
          )) {
        messages[entry.key] = Map<String, String>.unmodifiable(
          message.cast<String, String>(),
        );
      } else {
        throw const FormatException('Invalid translated message');
      }
      final expected =
          appMessagePlaceholders[entry.key] ?? const <String, int>{};
      final templates = message is String
          ? [message]
          : (message as Map<String, dynamic>).values.cast<String>();
      if (templates.any(
        (text) => !mapEquals(_placeholderCounts(text), expected),
      )) {
        throw const FormatException('Translated placeholder contract changed');
      }
    }
    return AppTranslations(locale, Map.unmodifiable(messages));
  }

  static AppTranslations? maybeOf(BuildContext context) =>
      Localizations.of<AppTranslations>(context, AppTranslations);

  String text(
    String english,
    String turkish, {
    Map<String, Object?> values = const {},
    num? pluralCount,
  }) {
    final tag = canonicalLanguageTag(locale);
    final id = appMessageId(english, turkish);
    final translated = _find(messages, id) ?? _find(courseMessages, id);
    var template = tag == 'tr' ? turkish : english;
    if (pluralCount == 1) {
      template =
          appMessagePluralSources[id]?[tag == 'tr' ? 'trOne' : 'enOne'] ??
          template;
    }
    if (translated is String) {
      template = translated;
    } else if (translated is Map<String, String> && pluralCount != null) {
      template = Intl.pluralLogic(
        pluralCount,
        locale: intlLocaleName(locale),
        // Catalog keys are grammatical categories, not exact-number overrides.
        useExplicitNumberCases: false,
        zero: translated['zero'],
        one: translated['one'],
        two: translated['two'],
        few: translated['few'],
        many: translated['many'],
        other: translated['other']!,
      );
    }
    // A damaged catalog cannot remove or invent the caller's placeholders.
    // Literal braces in course notation are not formatting instructions.
    final expected = values.keys.toSet();
    if (expected.isNotEmpty &&
        !setEquals(_placeholderCounts(template).keys.toSet(), expected)) {
      template = tag == 'tr' ? turkish : english;
    }
    // Tempo marks and arrow runs are left-to-right notation: isolate them so
    // an Arabic sentence cannot mirror `♩=60` into `60=♩` or `5→7` into `7→5`.
    if (tag == 'ar') template = isolateLtrNotation(template);
    return template.replaceAllMapped(_messagePlaceholder, (match) {
      final key = match.group(1)!;
      if (!values.containsKey(key)) return match.group(0)!;
      final value = values[key];
      final numberFormat = NumberFormat.decimalPattern(intlLocaleName(locale));
      String rendered;
      if (value is AppDecimal) {
        numberFormat.minimumFractionDigits = value.fractionDigits;
        numberFormat.maximumFractionDigits = value.fractionDigits;
        rendered = numberFormat.format(value.value);
      } else if (value is num) {
        rendered = numberFormat.format(value);
      } else {
        rendered = value?.toString() ?? '—';
      }
      if (tag == 'ar') {
        // Isolate embedded values (email, notation, numbers or user draft)
        // from the surrounding sentence without changing their contents.
        rendered = '\u2068$rendered\u2069';
      }
      return rendered;
    });
  }
}

final class AppTranslationsDelegate
    extends LocalizationsDelegate<AppTranslations> {
  const AppTranslationsDelegate({this.bundle});

  final AssetBundle? bundle;

  @override
  bool isSupported(Locale locale) => _supportsAppLocale(locale);

  // Cache identities follow the bundle, so fixtures and replacement bundles
  // cannot inherit another bundle's translations or source fallback.
  static final _ready = Expando<Map<String, AppTranslations>>();
  static final _pending = Expando<Map<String, Future<AppTranslations>>>();

  // YENİ-13: lazily loaded course catalogs, per bundle. `requested` is the
  // courses opened so far; `merged` the overlay of each loaded language.
  static final _courseState = Expando<_CourseL10nState>();

  static _CourseL10nState _stateOf(AssetBundle assets) =>
      _courseState[assets] ??= _CourseL10nState();

  /// Courses with a packaged language file (`assets/l10n/<tag>.<course>.json`).
  /// Written by hand: the DSP layer reaches this file, so it must not read the
  /// release policy. `openings_test` is red while an opened course is missing.
  static const shippedCourseCatalogs = {'gtr', 'ear', 'voc', 'pno'};

  /// More courses with words in the package. Only the entry file of the desk's
  /// trial build hands them in, before the app starts; no build flag is read
  /// here.
  static Set<String> trialCourseCatalogs = const {};

  /// en and tr catalogs stay whole (surface-honesty parity gate): no course files.
  static const wholeCatalogTags = {'en', 'tr'};

  /// Opens the language file of [course] for every language already loaded
  /// (and for any loaded later). A missing or damaged file never throws: the
  /// course text falls back to the source language like a missing id.
  static Future<void> ensureCourse(String course, {AssetBundle? bundle}) {
    // The files of a closed course are not packaged and not requested.
    if (!shippedCourseCatalogs.contains(course)) return Future.value();
    final assets = bundle ?? rootBundle;
    final state = _stateOf(assets);
    state.requested.add(course);
    return Future.wait([
      for (final tag in state.overlays.keys.toList())
        _loadCourseFile(assets, state, tag, course),
    ]);
  }

  static Future<void> _loadCourseFile(
    AssetBundle assets,
    _CourseL10nState state,
    String tag,
    String course,
  ) {
    if (wholeCatalogTags.contains(tag)) return Future.value();
    final key = '$tag/$course';
    return state.inFlight.putIfAbsent(key, () async {
      final overlay = state.overlays[tag]!;
      Object? decoded;
      try {
        decoded = jsonDecode(
          await assets
              .loadString('assets/l10n/$tag.$course.json', cache: false)
              .timeout(const Duration(seconds: 3)),
        );
        final parsed = AppTranslations.fromJson(
          localeForLanguageTag(tag),
          decoded,
        );
        overlay.addAll(parsed.messages);
      } on TimeoutException {
        AppCatalogLoadDiagnostics._record(tag, 'timeout');
        state.inFlight.remove(key); // the next call retries
      } on Object {
        AppCatalogLoadDiagnostics._record(tag, 'course_unreadable');
        state.inFlight.remove(key);
      }
    });
  }

  @override
  Future<AppTranslations> load(Locale locale) {
    final canonical = localeForLanguageTag(canonicalLanguageTag(locale));
    final tag = canonicalLanguageTag(canonical);
    final assets = bundle ?? rootBundle;
    final ready = _ready[assets] ??= <String, AppTranslations>{};
    final cached = ready[tag];
    if (cached != null) return SynchronousFuture<AppTranslations>(cached);
    final pending = _pending[assets] ??= <String, Future<AppTranslations>>{};
    return pending.putIfAbsent(
      tag,
      () => _readCatalog(assets, canonical).then((base) async {
        final state = _stateOf(assets);
        final overlay = state.overlays[tag] ??= <String, Object>{};
        final value = AppTranslations(base.locale, base.messages, overlay);
        // Shipped courses load with their language: no screen path depends on
        // a run-time ensureCourse call (a closed course is not packaged).
        // A language whose main catalog failed stays on source text, no more reads.
        if (base.messages.isNotEmpty) {
          for (final course in {
            ...shippedCourseCatalogs,
            ...trialCourseCatalogs,
            ...state.requested,
          }) {
            await _loadCourseFile(assets, state, tag, course);
          }
        }
        ready[tag] = value;
        pending.remove(tag);
        return value;
      }),
    );
  }

  Future<AppTranslations> _readCatalog(
    AssetBundle assets,
    Locale locale,
  ) async {
    final tag = canonicalLanguageTag(locale);
    // A missing/invalid asset is cached as an exact source fallback too.
    // Once prepared, nested Localizations load it synchronously. The fallback
    // is unchanged (OST-102); the reason is now counted and logged.
    String raw;
    try {
      raw = await assets
          .loadString('assets/l10n/$tag.json')
          .timeout(const Duration(seconds: 3));
    } on TimeoutException {
      AppCatalogLoadDiagnostics._record(tag, 'timeout');
      return AppTranslations(locale, const {});
    } on Object {
      AppCatalogLoadDiagnostics._record(tag, 'unreadable');
      return AppTranslations(locale, const {});
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on Object {
      AppCatalogLoadDiagnostics._record(tag, 'bad_json');
      return AppTranslations(locale, const {});
    }
    try {
      return AppTranslations.fromJson(locale, decoded);
    } on Object {
      AppCatalogLoadDiagnostics._record(tag, 'invalid_catalog');
      return AppTranslations(locale, const {});
    }
  }

  @override
  bool shouldReload(AppTranslationsDelegate old) =>
      !identical(old.bundle ?? rootBundle, bundle ?? rootBundle);
}

final class _CourseL10nState {
  final requested = <String>{};
  final overlays = <String, Map<String, Object>>{};
  final inFlight = <String, Future<void>>{};
}
