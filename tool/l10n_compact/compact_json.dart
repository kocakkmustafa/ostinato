import 'dart:convert';

/// OST-246: compact form of an l10n catalog for the packaged asset.
///
/// The readable file in the repository stays the single source; this only
/// re-serializes the same JSON on one line: same values, same key order, no
/// insignificant whitespace. `dart:convert` keeps non-ASCII text as is (it
/// escapes only quotes, backslashes and control characters), so the output is
/// valid UTF-8 JSON and deterministic for a given input. No third-party code.
String compactCatalogJson(String source) => jsonEncode(jsonDecode(source));

/// Length of a message id in the package; in the repository it has 16 signs.
/// `AppTranslations.fromJson` finds the whole id again.
const packedIdLength = 12;

/// The languages the app's own code carries (`appMessageIds`).
const sourceLanguages = {'en', 'tr'};

/// OS-06: what the package holds of a catalog: [compactCatalogJson] with short
/// ids and, for English and Turkish, only the plural forms. Their other
/// messages are word for word the source texts, which every caller hands in.
String packedCatalogJson(String source) {
  final catalog = jsonDecode(source) as Map<String, dynamic>;
  final messages = catalog['messages'] as Map<String, dynamic>;
  final own = sourceLanguages.contains(catalog['locale']);
  final packed = <String, Object?>{};
  for (final MapEntry(key: id, value: message) in messages.entries) {
    if (own && message is String) continue;
    final short = id.length > packedIdLength
        ? id.substring(0, packedIdLength)
        : id;
    if (packed.containsKey(short)) {
      throw StateError('two message ids begin with $short');
    }
    packed[short] = message;
  }
  return jsonEncode({...catalog, 'messages': packed});
}
