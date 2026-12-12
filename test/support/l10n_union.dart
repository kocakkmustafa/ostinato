// YENİ-13: lesson text lives in assets/l10n/<tag>.<course>.json next to the
// main catalog (en and tr stay whole). Tests that judge "the catalog of a
// language" read the union, exactly like the old single file.
import 'dart:convert';
import 'dart:io';

const _courseSuffixes = ['.gtr', '.ear', '.voc', '.pno'];

/// Main catalog JSON of [tag] with the messages of every course file merged in.
Map<String, dynamic> l10nJson(String tag) {
  final main =
      jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
          as Map<String, dynamic>;
  final messages = Map<String, dynamic>.of(
    main['messages'] as Map<String, dynamic>,
  );
  for (final suffix in _courseSuffixes) {
    final f = File('assets/l10n/$tag$suffix.json');
    if (!f.existsSync()) continue;
    final part = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    messages.addAll(part['messages'] as Map<String, dynamic>);
  }
  return {...main, 'messages': messages};
}

/// The union of every message of [tag].
Map<String, dynamic> l10nMessages(String tag) =>
    l10nJson(tag)['messages'] as Map<String, dynamic>;
