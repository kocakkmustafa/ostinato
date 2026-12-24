import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart';

/// The catalog id of a source pair: the first 16 hex digits of
/// `sha256(first + NUL + second)`, the rule of `tool/build_message_ids.py`.
///
/// Computed, never looked up: the generated table of all pairs holds every
/// source text of the product a second time (about 1 MB compressed). It stays
/// out of the release library as long as nothing under `lib/` refers to it.
String appMessageId(String first, String second) {
  final pair = (first, second);
  final known = _idOfPair[pair];
  if (known != null) return known;
  final digest = sha256.convert(utf8.encode('$first\u0000$second')).bytes;
  final id = [
    for (final byte in digest.take(8)) byte.toRadixString(16).padLeft(2, '0'),
  ].join();
  // Texts with a value written into them never repeat: keep the memory bounded.
  if (_idOfPair.length >= maxKnownMessageIds) _idOfPair.clear();
  return _idOfPair[pair] = id;
}

@visibleForTesting
const maxKnownMessageIds = 4096;

@visibleForTesting
int get knownMessageIdCount => _idOfPair.length;

final _idOfPair = <(String, String), String>{};
