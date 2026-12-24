import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_message_id.dart';

/// The app computes the id of a text instead of carrying the table of all
/// source pairs in its library.
void main() {
  test('the computed id is the id of the table, for every source pair', () {
    expect(appMessageIds, isNotEmpty);
    final wrong = [
      for (final e in appMessageIds.entries)
        if (appMessageId(e.key.$1, e.key.$2) != e.value) e.value,
    ];
    expect(wrong, isEmpty);
  });

  test(
    'asking again, also after the memory was emptied, gives the same id',
    () {
      final first = appMessageId('Ready', 'Hazır');
      expect(first, '00077e394f74e8ae');
      expect(appMessageId('Ready', 'Hazır'), first);
      for (var i = 0; i < 5000; i++) {
        appMessageId('Bar $i', 'Ölçü $i');
        expect(knownMessageIdCount, lessThanOrEqualTo(maxKnownMessageIds));
      }
      expect(appMessageId('Ready', 'Hazır'), first);
    },
  );

  test('nothing in lib refers to the table, so the release leaves it out', () {
    final users = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('app/app_message_ids.dart') &&
            RegExp(r'\bappMessageIds\b').hasMatch(
              // Doc comments may name it.
              f.readAsStringSync().replaceAll(RegExp(r'//[^\n]*'), ''),
            ))
          f.path,
    ];
    expect(users, isEmpty);
  });
}
