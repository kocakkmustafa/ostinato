// O2-068: from measured runs to what may be said about this release.
//
// Input: the results of `ost009_run_test.dart` (`ost009-sonuc/1`, numbers
// only). Output: `ost009-verdict/1`. The rules are the frozen ones (plan
// sections 3 to 9, pre-registration sections 1 to 5); nothing is chosen here:
//  - a cell is one phone, one instrument, one room; cells are never pooled;
//  - every denominator is written in full: planned, in the manifest, measured,
//    skipped, failed, left out by the sampling limit, never delivered;
//  - too few events give "insufficient", no events give "notMeasured", never 0;
//  - a run of another engine does not speak for this release;
//  - public and synthetic sounds are information and carry no judgement.
import 'dart:convert';

import 'listening_evidence.dart';
import 'metrics.dart';

const String kVerdictSchema = 'ost009-verdict/1';
const String kRunSchema = 'ost009-sonuc/1';

/// Plan section 9.
const int kMinRateDenominator = 30;
const int kMinPercentileObservations = 30;
const int kMinBlocks = 12;

const List<String> kPhones = ['C1', 'C2', 'C3'];
const List<String> kInstruments = ['GTR', 'NYL'];
const List<String> kRooms = ['O1', 'O2', 'O3'];
const List<String> kNegativeSets = ['KON', 'SES', 'ORN', 'MET'];
const int kNegativeEvents = 30;

/// Rows of the separate stress round (O2-067, pre-registration section 2.1).
/// They never enter a main cell; without a recording they stay unverified.
const List<String> kStressRows = [
  'old iPhone near the oldest supported system',
  'low-memory Android phone',
  'nylon-string guitar',
  'electric guitar, clean amplifier',
  'electric guitar without amplifier',
  'A = 440 Hz and 442 Hz',
  '10, 25 and 50 cents off',
  'Drop D',
  'neighbouring string ringing',
  'thick strings',
  'two notes at once',
  'speech in the room (licensed recording)',
  'first 100 ms',
  'wired and wireless sound route',
];

enum CriterionState { met, notMet, reported, insufficient, notMeasured }

/// How a limit is read: on the observed value or on the confidence limit.
enum LimitOn { observed, confidenceLimit }

enum _Kind { rate, percentile }

enum _Rooms { accuracy, noise }

typedef CriterionLimit = ({double value, LimitOn on});

final class Criterion {
  const Criterion._(
    this.id,
    this.title,
    this._path, {
    required this.atLeast,
    required String events,
    _Kind kind = _Kind.rate,
    _Rooms rooms = _Rooms.accuracy,
    this.rule,
    this.mainCellsOnly = false,
    this.proposal,
    this.step = .01,
  }) : _kind = kind,
       _rooms = rooms,
       _events = events;

  final String id, title;
  final List<String> _path;

  /// True: more is better, so the lower limit is the honest one.
  final bool atLeast;
  final _Kind _kind;
  final _Rooms _rooms;

  /// Which planned count the denominator belongs to.
  final String _events;

  /// A frozen acceptance rule; [mainCellsOnly] limits it to ANA-1 and ANA-2.
  final CriterionLimit? rule;
  final bool mainCellsOnly;

  /// A product target of 2026-12-19; a proposal, not an acceptance rule.
  final CriterionLimit? proposal;

  /// Rounding step of the suggested limit (plan section 5).
  final double step;
}

const List<Criterion> kCriteria = [
  Criterion._(
    'N1',
    'right note called correct',
    ['nota_pratik', 'dogru'],
    atLeast: true,
    events: 'notes',
    proposal: (value: .80, on: LimitOn.observed),
    step: .05,
  ),
  Criterion._(
    'N2',
    'right note called different',
    ['nota_pratik', 'farkli_nota'],
    atLeast: false,
    events: 'notes',
    proposal: (value: .03, on: LimitOn.observed),
  ),
  Criterion._(
    'N3',
    'right note not heard',
    ['nota_pratik', 'duyulamadi'],
    atLeast: false,
    events: 'notes',
    proposal: (value: .17, on: LimitOn.observed),
  ),
  Criterion._(
    'N4',
    'wrong target called correct (one of four)',
    ['nota_pratik', 'yanlis_kabul_birlesik'],
    atLeast: false,
    events: 'notes',
    rule: (value: maxWrongAcceptUpper, on: LimitOn.confidenceLimit),
    mainCellsOnly: true,
    proposal: (value: .03, on: LimitOn.observed),
  ),
  Criterion._(
    'A1',
    'tuner error, 95th percentile (cents)',
    ['akort', 'mutlak_hata_cent', 'p95'],
    atLeast: false,
    kind: _Kind.percentile,
    events: 'tuning',
    rule: (value: 5, on: LimitOn.confidenceLimit),
    step: .5,
  ),
  Criterion._(
    'A2',
    'tuner gave no safe reading',
    ['akort', 'ret'],
    atLeast: false,
    events: 'tuning',
  ),
  Criterion._(
    'A3',
    'first safe reading, 95th percentile (ms)',
    ['akort', 'ilk_guvenli_okuma_ms', 'p95'],
    atLeast: false,
    kind: _Kind.percentile,
    events: 'tuning',
    proposal: (value: 2000, on: LimitOn.observed),
    step: 5,
  ),
  Criterion._(
    'A4a',
    'in-tune string called in tune',
    ['akort', 'bant', 'akortlu_sinif_(|ref|<=2c)', 'akortlu_denen'],
    atLeast: true,
    events: 'tuned',
    step: .05,
  ),
  Criterion._(
    'A4b',
    'string that is off called in tune',
    ['akort', 'bant', 'akortsuz_sinif_(|ref|>=8c)', 'yanlis_akortlu'],
    atLeast: false,
    events: 'off',
  ),
  Criterion._(
    'A4c',
    'wrong direction shown',
    ['akort', 'bant', 'akortsuz_sinif_(|ref|>=8c)', 'yanlis_yon'],
    atLeast: false,
    events: 'off',
  ),
  Criterion._(
    'A5',
    'right string chosen',
    ['akort', 'tel_dogru'],
    atLeast: true,
    events: 'tuning',
    proposal: (value: .98, on: LimitOn.observed),
    step: .05,
  ),
  Criterion._(
    'ON1',
    'onsets, F1 within 50 ms',
    ['onset', 'F'],
    atLeast: true,
    kind: _Kind.percentile,
    events: 'onsets',
    proposal: (value: .90, on: LimitOn.observed),
    step: .05,
  ),
  Criterion._(
    'ON2',
    'onset time error, 95th percentile (ms)',
    ['onset', 'hata_ms_mutlak', 'p95'],
    atLeast: false,
    kind: _Kind.percentile,
    events: 'onsets',
    proposal: (value: 40, on: LimitOn.observed),
    step: 5,
  ),
  Criterion._(
    'ON3a',
    'onsets missed, of the real ones',
    ['onset', 'kacan'],
    atLeast: false,
    events: 'onsets',
    proposal: (value: .10, on: LimitOn.observed),
  ),
  Criterion._(
    'ON3b',
    'extra onsets, of the detected ones',
    ['onset', 'fazla'],
    atLeast: false,
    events: 'onsets',
    proposal: (value: .10, on: LimitOn.observed),
  ),
  Criterion._(
    'O3-N',
    'noise: wrong verdict on a note',
    ['nota_pratik', 'yanlis_hukum_(o3)'],
    atLeast: false,
    events: 'notes',
    rooms: _Rooms.noise,
    proposal: (value: .05, on: LimitOn.observed),
  ),
  Criterion._(
    'O3-A',
    'noise: wrong verdict of the tuner',
    ['akort', 'yanlis_hukum_(o3)'],
    atLeast: false,
    events: 'tuning',
    rooms: _Rooms.noise,
    proposal: (value: .05, on: LimitOn.observed),
  ),
];

/// One take: 32 notes, 18 states of tuning with 3 plucks, 32 + 16 onsets.
/// Steel string in the ordinary home is taken three times (protocol §9).
Map<String, int> plannedEvents(String instrument, String room) {
  final takes = instrument == 'GTR' && room == 'O2' ? 3 : 1;
  return {
    'notes': 32 * takes,
    'tuning': 54 * takes,
    'tuned': 18 * takes,
    'off': 36 * takes,
    'onsets': 48 * takes,
  };
}

/// The main cell's name, or null.
String? mainCellName(String device, String instrument, String room) =>
    instrument != 'GTR' || room != 'O2'
    ? null
    : switch (device) {
        'C1' => 'ANA-1',
        'C2' => 'ANA-2',
        _ => null,
      };

typedef Json = Map<String, Object?>;

typedef _Value = ({
  int? events,
  int n,
  int? blocks,
  double? value,
  double? lo,
  double? hi,
});

Object? _at(Json cell, List<String> path) {
  Object? o = cell;
  for (final k in path) {
    if (o is! Map) return null;
    o = o[k];
  }
  return o;
}

double? _double(Object? v) => (v as num?)?.toDouble();

_Value? _read(Json cell, Criterion c) {
  if (c.id == 'ON3a' || c.id == 'ON3b') {
    final on = cell['onset'];
    if (on is! Map) return null;
    final matched = on['eslesen'] as int;
    final count = on[c._path.last] as int;
    final r = wilson95(count, matched + count);
    if (r.n == 0) return null;
    return (
      events: count,
      n: r.n,
      blocks: on['kayit'] as int,
      value: r.rate,
      lo: r.lo,
      hi: r.hi,
    );
  }
  final o = _at(cell, c._path);
  if (o is! Map || o['n'] == 0) return null;
  if (o['basari'] case final int hits) {
    // The limits belong to the counts; a changed count alone is no result.
    final own = wilson95(hits, o['n'] as int).toJson();
    if (own['ga_alt'] != o['ga_alt'] || own['ga_ust'] != o['ga_ust']) {
      throw FormatException('${c.id}: the limits do not fit the counts');
    }
  }
  final block = cell[c._path.first]! as Map;
  // A class of the tuner has its own number of blocks.
  final parent = _at(cell, c._path.sublist(0, c._path.length - 1)) as Map;
  return (
    events: o['basari'] as int?,
    n: o['n'] as int,
    blocks:
        (o['kume'] ??
                parent['${c._path.last}_kume'] ??
                parent['kume'] ??
                block['kume'] ??
                block['kayit'])
            as int?,
    value: _double(o['oran'] ?? o['deger']),
    lo: _double(o['ga_alt']),
    hi: _double(o['ga_ust']),
  );
}

bool _sufficient(Criterion c, _Value v) => c._kind == _Kind.rate
    ? v.n >= kMinRateDenominator
    : v.n >= kMinPercentileObservations && (v.blocks ?? 0) >= kMinBlocks;

CriterionState _against(Criterion c, _Value v, CriterionLimit limit) {
  final x = limit.on == LimitOn.observed
      ? v.value
      : c.atLeast
      ? v.lo
      : v.hi;
  if (x == null) return CriterionState.insufficient;
  final ok = c.atLeast ? x >= limit.value - 1e-12 : x <= limit.value + 1e-12;
  return ok ? CriterionState.met : CriterionState.notMet;
}

Json _limitJson(CriterionLimit l, CriterionState s) => {
  'limit': l.value,
  'on': l.on.name,
  'state': s.name,
};

/// [mainCell]: null = not a main cell. [judge] false = information only.
Json _criterionRow(
  Criterion c,
  Json? cell, {
  required int? planned,
  required String? mainCell,
  required bool judge,
}) {
  final v = cell == null ? null : _read(cell, c);
  final enough = v != null && _sufficient(c, v);
  final hasRule =
      judge && c.rule != null && (!c.mainCellsOnly || mainCell != null);
  CriterionState limitState(CriterionLimit l) => v == null
      ? CriterionState.notMeasured
      : !enough
      ? CriterionState.insufficient
      : _against(c, v, l);
  var rule = hasRule ? limitState(c.rule!) : null;
  // Plan section 8: below 73 notes nothing is removed, one more take is asked.
  if (c.id == 'N4' &&
      rule == CriterionState.notMet &&
      v!.n < minNotesForProof) {
    rule = CriterionState.insufficient;
  }
  return {
    'id': c.id,
    'title': c.title,
    'state':
        (rule ??
                (v == null
                    ? CriterionState.notMeasured
                    : !enough
                    ? CriterionState.insufficient
                    : CriterionState.reported))
            .name,
    'planned': ?planned,
    'n': v?.n,
    'blocks': v?.blocks,
    'events': ?v?.events,
    'value': v?.value,
    'lower95': v?.lo,
    'upper95': v?.hi,
    if (hasRule) 'rule': _limitJson(c.rule!, rule!),
    // Pre-registration section 5 proposes for the main cells; noise has a
    // table of its own.
    if (judge &&
        c.proposal != null &&
        (mainCell != null || c._rooms == _Rooms.noise))
      'proposal': _limitJson(c.proposal!, limitState(c.proposal!)),
  };
}

/// Every event of the plan, and where it went. The parts add up to [planned].
Json _denominators(Json? cell, Map<String, int>? planned) {
  final coverage = (cell?['kapsam'] as Map?) ?? const {};
  Json row(String key, String? plannedKey) {
    final c = (coverage[key] as Map?) ?? const {};
    int n(String k) => (c[k] as int?) ?? 0;
    final manifest = n('manifest');
    final plan = planned?[plannedKey];
    if (plan != null && manifest > plan) {
      throw StateError('$key: $manifest events, only $plan planned');
    }
    return {
      'planned': ?plan,
      'measured': n('olculen'),
      'skipped': n('atlanan'),
      'failed': n('hatali'),
      'notSampled': n('secilmedi'),
      if (plan != null) 'notDelivered': plan - manifest,
    };
  }

  final onset = coverage['onset_kayit'] as Map?;
  final onsets = (cell?['onset'] as Map?)?['referans'] as int? ?? 0;
  final plannedOnsets = planned?['onsets'];
  if (plannedOnsets != null && onsets > plannedOnsets) {
    throw StateError('onsets: $onsets, only $plannedOnsets planned');
  }
  return {
    'notes': row('nota', 'notes'),
    'tuning': row('akort', 'tuning'),
    if (onset != null)
      'onsetRecordings': {
        'measured': onset['olculen'],
        'withoutResult': (onset['manifest'] as int) - (onset['olculen'] as int),
      },
  };
}

Json _startLosses(Json? cell) {
  final b = cell?['baslangic'] as Map?;
  Json? row(String key) {
    final r = b?[key] as Map?;
    if (r == null) return null;
    final lost = r['duyulamadi'] as Map, none = r['atak_bulunamadi'] as Map;
    if (lost['n'] == 0) return null;
    return {
      'n': lost['n'],
      'notHeard': lost['basari'],
      'lower95': lost['ga_alt'],
      'upper95': lost['ga_ust'],
      'noOnsetFound': none['basari'],
    };
  }

  final on = cell?['onset'] as Map?;
  return {
    'firstNoteOfTheFile': row('dosyanin_ilk_notasi'),
    'separateNotes': row('ayrik'),
    'connectedPlaying': row('bagli'),
    'onsets': on == null
        ? null
        : {
            'real': on['referans'],
            'matched': on['eslesen'],
            'missed': on['kacan'],
            'extra': on['fazla'],
          },
  };
}

bool _isPhone(String device) => RegExp(r'^C\d+$').hasMatch(device);

String _cellId(Object? d, Object? i, Object? r) => '$d·$i·$r';

String _support(String room, List<Json> rows, Json? cell) {
  if (cell == null) return 'notMeasured';
  final byId = {for (final r in rows) r['id']! as String: r};
  if (room == 'O3') {
    final states = [
      for (final id in const ['O3-N', 'O3-A'])
        (byId[id]!['proposal']! as Map)['state'],
    ];
    if (states.every((s) => s == CriterionState.met.name)) {
      return 'abstentionOnly';
    }
    return states.contains(CriterionState.notMet.name)
        ? 'wrongVerdictsInNoise'
        : 'insufficient';
  }
  final rules = [
    for (final r in rows)
      if (r['rule'] case final Map rule) rule['state'],
  ];
  if (rules.contains(CriterionState.notMet.name)) return 'ruleNotMet';
  bool enough(String id) =>
      byId[id]!['state'] != CriterionState.notMeasured.name &&
      byId[id]!['state'] != CriterionState.insufficient.name;
  return const ['N1', 'N2', 'N3', 'N4', 'A1'].every(enough)
      ? 'enoughData'
      : 'insufficient';
}

/// Plan section 5 with H-11: the limit the worst sufficient cell can carry.
List<Json> _suggested(Map<String, List<Json>> accuracyCells) {
  final out = <Json>[];
  for (final c in kCriteria.where((c) => c._rooms == _Rooms.accuracy)) {
    String? worstCell;
    double? worst;
    for (final MapEntry(:key, :value) in accuracyCells.entries) {
      final r = value.firstWhere((r) => r['id'] == c.id);
      final state = r['state'];
      // Plan section 6 leaves out fewer than 30 notes. N4 also asks for one
      // more take below 73, and that never hides a worse cell.
      final counts =
          c.id == 'N4' && (r['n'] as int? ?? 0) >= kMinRateDenominator;
      if (state == CriterionState.notMeasured.name ||
          state == CriterionState.insufficient.name && !counts) {
        continue;
      }
      final x = r[c.atLeast ? 'lower95' : 'upper95'] as double?;
      if (x == null) continue;
      if (worst == null || (c.atLeast ? x < worst : x > worst)) {
        worst = x;
        worstCell = key;
      }
    }
    if (worst == null) continue;
    final steps = worst / c.step;
    final rounded = c.atLeast
        ? (steps + 1e-9).floor() * c.step
        : (steps - 1e-9).ceil() * c.step;
    out.add({
      'id': c.id,
      'direction': c.atLeast ? 'atLeast' : 'atMost',
      'limit': double.parse(rounded.toStringAsFixed(4)),
      'fromCell': worstCell,
      'confidenceLimit': worst,
    });
  }
  return out;
}

/// The counts of the two main cells, only from runs of [engine].
ListeningEvidence evidenceOf(List<Json> runs, {required String engine}) {
  final cells = _phoneCells(runs, engine);
  MainCellEvidence of(String device) {
    final cell = cells[_cellId(device, 'GTR', 'O2')];
    final r = cell == null
        ? null
        : _at(cell, const ['nota_pratik', 'yanlis_kabul_birlesik']) as Map?;
    if (r == null || r['n'] == 0) return const MainCellEvidence.notMeasured();
    return MainCellEvidence(
      notes: r['n'] as int,
      wrongAccepts: r['basari'] as int,
    );
  }

  return ListeningEvidence(ana1: of('C1'), ana2: of('C2'));
}

/// The classes of pre-registration section 2 a slot can hold. A fixed word,
/// because the page prints it: a phone's own name often holds a person's.
const Map<String, List<String>> kPhoneClasses = {
  'C1': ['current iPhone', 'old iPhone'],
  'C2': ['mid-range Android', 'low-end Android'],
  'C3': ['mid-range Android', 'low-end Android'],
};

/// Which phone it was (pre-registration section 2), or null.
String? _phoneClass(Json run, String device) =>
    (run['telefon'] as Map?)?[device] as String?;

List<Json> _cellsOf(Json run) => (run['hucreler']! as List).cast<Json>();

Map<String, Json> _phoneCells(List<Json> runs, String engine) {
  final out = <String, Json>{};
  final heardIn = <String, (Json, String)>{};
  for (final run in runs) {
    if (run['schema'] != kRunSchema) {
      throw FormatException('unknown run schema ${run['schema']}');
    }
    if (run['motor'] != engine) continue;
    for (final cell in _cellsOf(run)) {
      final device = cell['cihaz']! as String;
      if (!_isPhone(device)) continue;
      final id = _cellId(device, cell['enstruman'], cell['ortam']);
      // The name of a cell alone does not make its sounds a phone's.
      if (kPhoneClasses.containsKey(device) &&
          !kPhoneClasses[device]!.contains(_phoneClass(run, device))) {
        throw StateError(
          '$id: OST009_PHONES has to say which phone $device is: '
          '${kPhoneClasses[device]!.join(' or ')}',
        );
      }
      final coverage = cell['kapsam'];
      if (coverage is! Map) throw StateError('$id: no denominators');
      for (final MapEntry(:key, :value) in coverage.entries) {
        final c = value as Map;
        if ((c['hatali'] ?? 0) != 0 || (c['secilmedi'] ?? 0) != 0) {
          throw StateError('$id: the run is not complete ($key)');
        }
      }
      if (cell['yinelenen'] != 0) {
        throw StateError('$id: the same note of the same file twice');
      }
      final sounds = cell['ses'];
      if (sounds is! List || sounds.isEmpty) {
        throw StateError('$id: the run does not say which files it heard');
      }
      for (final sound in sounds.cast<String>()) {
        final (firstRun, firstDevice) = heardIn.putIfAbsent(
          sound,
          () => (run, device),
        );
        if (!identical(firstRun, run) || firstDevice != device) {
          throw StateError('$id: a file that already spoke for $firstDevice');
        }
      }
      if (out.containsKey(id)) {
        throw StateError('$id twice: cells are never pooled');
      }
      out[id] = cell;
    }
  }
  return out;
}

/// Only a run whose label carries this word counts as not seen while the
/// listening was built; a label that says nothing counts as seen.
const String kUnseenLabel = 'görülmemiş';

bool _seenBefore(String label) =>
    !label.contains(kUnseenLabel) || label.contains('görülmüş');

/// Rooms of `sample_rooms.dart` in which nobody plays. Their table asks for
/// notes that do not exist, so every rate but one of it would mislead.
const String kSilenceRoom = '-silence';

/// Rooms of `sample_rooms.dart` with the guitar off its tuning ("O2-p35c").
bool isDriftRoom(Object? room) => RegExp(r'-[mp]\d+c$').hasMatch('$room');

/// [runs]: decoded results, each with its `motor` (engine identity) and `ad`
/// (name). [engine]: the identity of the release's own files.
Json buildVerdict(List<Json> runs, {required String engine}) {
  final contents = <String>{};
  for (final run in runs) {
    // The name is printed: a folder may carry a person's name, a run may not.
    if (!RegExp(r'^[a-z]+(-[a-z0-9]+)*$').hasMatch('${run['ad']}')) {
      throw FormatException('run name "${run['ad']}": a-z, 0-9 and "-" only');
    }
    if (!contents.add('${run['motor']} ${jsonEncode(run['hucreler'])}')) {
      throw StateError('${run['ad']}: the same run twice');
    }
    for (final cell in _cellsOf(run)) {
      if ('${cell['ortam']}'.endsWith(kSilenceRoom)) {
        throw StateError('${run['ad']}: a silence run is no table of rates');
      }
    }
  }
  final phones = _phoneCells(runs, engine);
  Json runOf(Json cell) => runs.firstWhere((r) => _cellsOf(r).contains(cell));
  final known = <String>{};
  final cells = <Json>[];
  final accuracy = <String, List<Json>>{};
  for (final device in kPhones) {
    for (final instrument in kInstruments) {
      for (final room in kRooms) {
        final id = _cellId(device, instrument, room);
        known.add(id);
        final cell = phones[id];
        final main = mainCellName(device, instrument, room);
        final planned = plannedEvents(instrument, room);
        final rows = [
          for (final c in kCriteria)
            if (c._rooms == _Rooms.accuracy || room == 'O3')
              _criterionRow(
                c,
                cell,
                planned: planned[c._events],
                mainCell: main,
                judge: (c._rooms == _Rooms.noise) == (room == 'O3'),
              ),
        ];
        // The third phone's three-take cell never picks the worst cell.
        final extra = device == 'C3' && instrument == 'GTR' && room == 'O2';
        if (room != 'O3' && !extra) accuracy[id] = rows;
        cells.add({
          'cell': id,
          'mainCell': ?main,
          'support': _support(room, rows, cell),
          if (cell != null) ...{
            'phone': _phoneClass(runOf(cell), device),
            'sessions': runOf(cell)['oturum'],
            'source': cell['kaynak'],
          },
          'denominators': _denominators(cell, planned),
          'criteria': rows,
          'startLosses': _startLosses(cell),
          if (cell?['nota_pratik'] case final Map notes) ...{
            'pitches': notes['hedef_perde'],
            'pitchesWithWrongAccept': notes['yanlis_kabul_perde'],
          },
        });
      }
    }
  }
  final negative = <Json>[];
  for (final device in const ['C1', 'C2']) {
    for (final set in kNegativeSets) {
      final id = _cellId(device, 'NEG', set);
      known.add(id);
      final cell = phones[id];
      final r = cell == null
          ? null
          : _at(cell, const ['nota_pratik', 'dogru']) as Map?;
      final n = (r?['n'] as int?) ?? 0;
      negative.add({
        'cell': id,
        'planned': kNegativeEvents,
        'denominators': _denominators(cell, const {
          'notes': kNegativeEvents,
        })['notes'],
        'n': n == 0 ? null : n,
        'calledCorrect': n == 0 ? null : r!['basari'],
        'upper95': n == 0 ? null : r!['ga_ust'],
        'proposal': {
          'limit': 0,
          'on': LimitOn.observed.name,
          'state':
              (n == 0
                      ? CriterionState.notMeasured
                      : (r!['basari'] as int) > 0
                      ? CriterionState.notMet
                      : n < kNegativeEvents
                      ? CriterionState.insufficient
                      : CriterionState.met)
                  .name,
        },
      });
    }
  }
  // A phone cell the plan does not know would vanish from every table.
  final strangers = phones.keys.where((id) => !known.contains(id)).toList();
  if (strangers.isNotEmpty) {
    throw StateError('cells outside the plan: ${strangers.join(', ')}');
  }
  final evidence = evidenceOf(runs, engine: engine);
  return {
    'schema': kVerdictSchema,
    'engine': engine,
    'card': {
      'rule': 'H-10',
      'decision': correctionCardDecision(evidence).name,
      'ANA-1': evidence.ana1.toString(),
      'ANA-2': evidence.ana2.toString(),
    },
    'phoneCells': cells,
    'negativeSets': negative,
    'stressRound': [
      for (final row in kStressRows)
        {'row': row, 'state': CriterionState.notMeasured.name},
    ],
    'suggestedLimits': _suggested(accuracy),
    'information': [
      for (final run in runs)
        for (final cell in _cellsOf(run))
          if (!_isPhone(cell['cihaz']! as String) || run['motor'] != engine)
            {
              'run': run['ad'],
              'speaksForThisEngine': run['motor'] == engine,
              'seenBefore': _seenBefore('${cell['etiket']}'),
              'cell': _cellId(cell['cihaz'], cell['enstruman'], cell['ortam']),
              'drift': isDriftRoom(cell['ortam']),
              'recordings': cell['kayit'],
              'source': cell['kaynak'],
              'licence': cell['lisans'],
              'denominators': _denominators(cell, null),
              'criteria': [
                for (final c in kCriteria)
                  // The row for noise is only about the room with noise.
                  if ((c._rooms == _Rooms.accuracy || cell['ortam'] == 'O3') &&
                      _read(cell, c) != null)
                    _criterionRow(
                      c,
                      cell,
                      planned: null,
                      mainCell: null,
                      judge: false,
                    ),
              ],
              'startLosses': _startLosses(cell),
            },
    ],
  };
}
