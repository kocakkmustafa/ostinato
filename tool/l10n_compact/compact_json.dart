import 'dart:convert';

/// OST-246: compact form of an l10n catalog for the packaged asset.
///
/// The readable file in the repository stays the single source; this only
/// re-serializes the same JSON on one line: same values, same key order, no
/// insignificant whitespace. `dart:convert` keeps non-ASCII text as is (it
/// escapes only quotes, backslashes and control characters), so the output is
/// valid UTF-8 JSON and deterministic for a given input. No third-party code.
String compactCatalogJson(String source) => jsonEncode(jsonDecode(source));
