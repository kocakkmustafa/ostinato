/// The public texts that change when a closed part of the app opens
/// (`docs/openings/README.md`): support answers, store listings and the iOS
/// microphone text, in 14 languages.
///
///     dart run tool/opening_texts.dart          # do the texts fit the switches?
///     dart run tool/opening_texts.dart --write  # make them fit
///
/// The switches are read from `lib/app/ostinato_release_policy.dart`; this file
/// never changes them.
library;

import 'dart:convert';
import 'dart:io';

const String policyPath = 'lib/app/ostinato_release_policy.dart';
const String openingsPath = 'docs/openings';

const List<String> openingTags = <String>[
  'en',
  'tr',
  'ar',
  'de',
  'es-419',
  'fr',
  'hi',
  'id',
  'it',
  'ja',
  'ko',
  'pl',
  'pt-BR',
  'zh-Hans',
];

typedef Slot = ({String kind, List<String> switches});

/// What `docs/openings/slots.json` says: the switches by their short name, and
/// for each text the kind of file it stands in and the switches it follows.
class Openings {
  Openings._(this.root, this.constants, this.slots, this.texts);

  factory Openings.read([String root = '.']) {
    Object? json(String name) =>
        jsonDecode(File('$root/$openingsPath/$name').readAsStringSync());
    final index = json('slots.json')! as Map<String, dynamic>;
    return Openings._(
      root,
      (index['switches'] as Map<String, dynamic>).cast<String, String>(),
      <String, Slot>{
        for (final e in (index['slots'] as Map<String, dynamic>).entries)
          e.key: (
            kind: (e.value as Map<String, dynamic>)['kind'] as String,
            switches: ((e.value as Map<String, dynamic>)['switches'] as List)
                .cast<String>(),
          ),
      },
      <String, Map<String, Map<String, String>>>{
        for (final tag in openingTags)
          tag: <String, Map<String, String>>{
            for (final e
                in (json('$tag.json')! as Map<String, dynamic>).entries)
              e.key: (e.value as Map<String, dynamic>).cast<String, String>(),
          },
      },
    );
  }

  final String root;

  /// Short name of a switch to its constant in the release policy.
  final Map<String, String> constants;
  final Map<String, Slot> slots;

  /// Language, slot, variant ("closed", "voice", "voice+piano") to the text.
  final Map<String, Map<String, Map<String, String>>> texts;

  /// The switches that are on in the release policy. One that is no longer
  /// there was taken out after its opening (O2-091), so it counts as on.
  Set<String> openToday() {
    final policy = File('$root/$policyPath').readAsStringSync();
    return <String>{
      for (final MapEntry(key: name, value: constant) in constants.entries)
        if (!RegExp('const bool $constant\\s*=\\s*false;').hasMatch(policy))
          name,
    };
  }

  /// The variant of [slot] while the switches [on] are on.
  String variant(String slot, Set<String> on) {
    final open = slots[slot]!.switches.where(on.contains);
    return open.isEmpty ? 'closed' : open.join('+');
  }

  /// Every variant [slot] must have: one for each set of its switches.
  Set<String> variants(String slot) {
    final switches = slots[slot]!.switches;
    return <String>{
      for (var bits = 0; bits < 1 << switches.length; bits++)
        variant(slot, <String>{
          for (var i = 0; i < switches.length; i++)
            if (bits & 1 << i != 0) switches[i],
        }),
    };
  }

  /// The files a text of [kind] stands in.
  List<String> files(String kind, String tag) => switch (kind) {
    'support' => <String>[
      tag == 'en' || tag == 'tr'
          ? 'docs/support/FAQ.md'
          : 'docs/support/FAQ.$tag.md',
    ],
    'listing' => <String>[
      switch (tag) {
        'en' => 'docs/store/listing.json',
        'tr' => 'docs/store/listing.tr-TR.json',
        _ => 'docs/store/listing.$tag.json',
      },
    ],
    'ios' => <String>[
      'ios/Runner/$tag.lproj/InfoPlist.strings',
      if (tag == 'en') 'ios/Runner/Info.plist',
    ],
    _ => throw FormatException('unknown kind $kind'),
  };

  /// [text] as it is spelled inside a file of [kind].
  static String spelled(String kind, String text) {
    if (kind == 'support') return text;
    final json = jsonEncode(text);
    return json.substring(1, json.length - 1);
  }

  /// [content] of [file] in [tag], with the texts for the switches [on].
  /// A text that is not there exactly once is put into [problems].
  String fit(
    String content,
    String file,
    String tag,
    Set<String> on,
    List<String> problems,
  ) {
    var out = content;
    for (final MapEntry(key: slot, value: byVariant) in texts[tag]!.entries) {
      final kind = slots[slot]!.kind;
      if (!files(kind, tag).contains(file)) continue;
      // The longest first: one variant may be the start of another.
      final spellings =
          byVariant.values.map((text) => spelled(kind, text)).toSet().toList()
            ..sort((a, b) => b.length.compareTo(a.length));
      final any = RegExp(spellings.map(RegExp.escape).join('|'));
      final found = any.allMatches(out).length;
      if (found != 1) {
        problems.add('$file: $tag $slot stands there $found times');
        continue;
      }
      final wanted = spelled(kind, byVariant[variant(slot, on)]!);
      out = out.replaceFirstMapped(any, (_) => wanted);
    }
    return out;
  }

  /// Every file with an opening text, in the state of the switches [on].
  Map<String, String> state(Set<String> on, List<String> problems) {
    final out = <String, String>{};
    for (final tag in openingTags) {
      for (final kind in <String>{for (final s in slots.values) s.kind}) {
        for (final file in files(kind, tag)) {
          out[file] = fit(
            out[file] ?? File('$root/$file').readAsStringSync(),
            file,
            tag,
            on,
            problems,
          );
        }
      }
    }
    return out;
  }
}

void main(List<String> args) {
  final openings = Openings.read();
  final on = openings.openToday();
  final problems = <String>[];
  final wrong = <String>[];
  for (final MapEntry(key: file, value: text)
      in openings.state(on, problems).entries) {
    if (File(file).readAsStringSync() != text) wrong.add(file);
  }
  stdout.writeln('open: ${on.isEmpty ? 'nothing' : on.join(', ')}');
  problems.forEach(stderr.writeln);
  if (problems.isNotEmpty) {
    exitCode = 1; // nothing is written over a text nobody recognises
    return;
  }
  if (args.contains('--write')) {
    final state = openings.state(on, problems);
    for (final file in wrong) {
      File(file).writeAsStringSync(state[file]!);
      stdout.writeln('written: $file');
    }
    return;
  }
  for (final file in wrong) {
    stderr.writeln('does not fit the switches: $file');
  }
  if (wrong.isNotEmpty) exitCode = 1;
}
