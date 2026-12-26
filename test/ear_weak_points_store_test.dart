// OST-080 — kulak zayıf nokta kaydı: yalnız cihazda, hesap klasöründe, veri en
// aza (ders kimliği + sayılar + zaman). Kayıt YALNIZ kulak dersleri için tutulur.
// Bozuk/okunamayan dosya çökertmeden boş sayılır. Sıfırlama (resetDevice) ve
// hesap silme dosyayı siler — bu testler ÖNCE KIRMIZI yazıldı.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/course/ear_weak_points.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

const _alice = '00000000-0000-4000-8000-000000000001';
const _bob = '00000000-0000-4000-8000-000000000002';

late Directory _root;

// Saat sabit: testler 2026-12-01..05 tarihli kayıtlar yazar; gerçek saatten
// bağımsız kalsın diye depoya "şimdi" enjekte edilir.
final DateTime _now = DateTime.utc(2026, 12, 31, 12);

EarWeakPointsStore _store({String? account}) => EarWeakPointsStore(
  directoryProvider: () async => _root,
  accountUserId: account,
  now: () => _now,
);

File _file({String? account}) => File(
  '${accountDataDirectory(_root, account).path}/${EarWeakPointsStore.fileName}',
);

Future<bool> _rec(
  EarWeakPointsStore s,
  int day,
  int matched, {
  String lesson = 'ear-s1-m01-01',
  String course = earCourseId,
  int firstTries = 10,
  bool passed = false,
}) => s.record(
  course: course,
  lessonId: lesson,
  firstTries: firstTries,
  matched: matched,
  passed: passed,
  at: DateTime.utc(2026, 12, day, 9),
);

void main() {
  setUp(() => _root = Directory.systemTemp.createTempSync('ear_weak_'));
  tearDown(() => _root.deleteSync(recursive: true));

  test('dosya adı ve yeri: hesap klasörü, v1_ear_weak_points.v1.json', () {
    expect(EarWeakPointsStore.fileName, 'v1_ear_weak_points.v1.json');
  });

  test(
    'yalnız kulak kaydı tutulur; gitar/ses/piyano dosya OLUŞTURMAZ',
    () async {
      final s = _store();
      for (final course in ['gtr', 'voc', 'pno', '', 'EAR']) {
        expect(await _rec(s, 1, 3, course: course), isFalse, reason: course);
      }
      expect(_file().existsSync(), isFalse);
      expect(await s.weakPoints(), isEmpty);
    },
  );

  test('geçersiz girdi yazmaz', () async {
    final s = _store();
    expect(await _rec(s, 1, 3, lesson: ''), isFalse);
    expect(await _rec(s, 1, 3, lesson: 'ear|x'), isFalse);
    expect(await _rec(s, 1, 0, firstTries: 0), isFalse);
    expect(await _rec(s, 1, -1), isFalse);
    expect(await _rec(s, 1, 11), isFalse); // matched > firstTries
    expect(_file().existsSync(), isFalse);
  });

  test('yaz → oku turu; pencere son 3', () async {
    final s = _store();
    for (var d = 1; d <= 4; d++) {
      expect(await _rec(s, d, d), isTrue);
    }
    final loaded = await s.load();
    expect(loaded.keys, ['ear-s1-m01-01']);
    expect(loaded['ear-s1-m01-01']!.map((e) => e.at.day), [2, 3, 4]);
  });

  test('özet: iki kötü sonuç → zayıf nokta', () async {
    final s = _store();
    await _rec(s, 1, 4);
    await _rec(s, 2, 5);
    final weak = await s.weakPoints();
    expect(weak.single.lessonId, 'ear-s1-m01-01');
    expect(weak.single.matched, 9);
    expect(weak.single.firstTries, 20);
  });

  test('özet: katalogda olmayan ders süzülür', () async {
    final s = _store();
    await _rec(s, 1, 4);
    await _rec(s, 2, 5);
    expect(await s.weakPoints(knownLessonIds: {'ear-other'}), isEmpty);
  });

  test(
    'dosya yalnız ders kimliği, sayılar, zaman ve geçti bilgisi taşır',
    () async {
      final s = _store();
      await _rec(s, 1, 4, passed: false);
      final json =
          jsonDecode(_file().readAsStringSync()) as Map<String, Object?>;
      expect(json.keys.toSet(), {'schemaVersion', 'records'});
      expect(json['schemaVersion'], 1);
      final rec = (json['records'] as List).single as Map<String, Object?>;
      expect(rec.keys.toSet(), {'lessonId', 'results'});
      final res = (rec['results'] as List).single as Map<String, Object?>;
      expect(res.keys.toSet(), {'at', 'firstTries', 'matched', 'passed'});
    },
  );

  test('hesap yalıtımı: A hesabının kaydını B görmez', () async {
    await _rec(_store(account: _alice), 1, 4);
    await _rec(_store(account: _alice), 2, 4);
    expect(await _store(account: _alice).weakPoints(), isNotEmpty);
    expect(await _store(account: _bob).weakPoints(), isEmpty);
    expect(await _store().weakPoints(), isEmpty);
  });

  group('ders kimliği sınırı (depo kendi girişini doğrular)', () {
    final longId = 'ear-${'a' * 61}'; // 65 karakter
    final maxId = 'ear-${'a' * 60}'; // 64 karakter
    final bads = <String>[
      'ear',
      'ear-',
      'ear--x',
      'gtr-s1-m01-01',
      'EAR-s1-m01-01',
      'ear-S1',
      'ear s1',
      'ear-s1/../x',
      'ear-ünicode',
      'ear-s1\n',
      longId,
    ];
    for (var i = 0; i < bads.length; i++) {
      test('yazma reddedilir (#$i)', () async {
        final s = _store();
        expect(await _rec(s, 1, 4, lesson: bads[i]), isFalse);
        expect(_file().existsSync(), isFalse);
      });
    }

    test('gerçek katalog kimliği biçimleri kabul edilir', () async {
      final s = _store();
      expect(await _rec(s, 1, 4, lesson: 'ear-s1-m01-01'), isTrue);
      expect(await _rec(s, 1, 4, lesson: maxId), isTrue);
    });

    test(
      'dosyadaki sınır dışı kimlik dosyayı bozuk sayar (boş, çökmez)',
      () async {
        final f = _file()..createSync(recursive: true);
        f.writeAsStringSync(
          '{"schemaVersion":1,"records":[{"lessonId":"gtr-x","results":'
          '[{"at":"2026-12-01T09:00:00.000Z","firstTries":10,"matched":3,"passed":false}]}]}',
        );
        expect(await _store().load(), isEmpty);
        expect(await _rec(_store(), 2, 4), isTrue); // sonraki kayıt onarır
      },
    );
  });

  group('gelecek tarihli kayıt pencereyi kilitlemez', () {
    Future<bool> future(
      EarWeakPointsStore s, {
      bool passed = false,
      int matched = 2,
    }) => s.record(
      course: earCourseId,
      lessonId: 'ear-s1-m01-01',
      firstTries: 10,
      matched: matched,
      passed: passed,
      at: _now.add(const Duration(days: 400)),
    );

    test('yazma: gelecekteki "at" şimdiye kırpılır', () async {
      final s = _store();
      expect(await future(s, matched: 4), isTrue);
      final saved = (await s.load())['ear-s1-m01-01']!.single;
      expect(saved.at, _now);
    });

    test('kırpılan kayıt sonraki gerçek sonuçları pencereden düşürmez', () async {
      final s = _store();
      for (var i = 0; i < 3; i++) {
        await future(s);
      }
      // Gerçek (şimdi) sonuç: geçti. Pencerenin SON sonucu o olmalı → zayıf değil.
      await s.record(
        course: earCourseId,
        lessonId: 'ear-s1-m01-01',
        firstTries: 10,
        matched: 9,
        passed: true,
        at: _now,
      );
      expect(await s.weakPoints(), isEmpty);
    });

    // O2-116: the phone's clock was set back after these results were saved.
    group('clock set back', () {
      const other = 'ear-s1-m01-02';
      EarWeakPointsStore at(DateTime now) => EarWeakPointsStore(
        directoryProvider: () async => _root,
        now: () => now,
      );
      final back = _now.subtract(const Duration(days: 400));
      List<String> names() => [
        for (final f in _root.listSync(recursive: true))
          if (f is File) f.uri.pathSegments.last,
      ];
      Future<bool> play(
        EarWeakPointsStore s,
        String lesson, {
        bool passed = false,
      }) => s.record(
        course: earCourseId,
        lessonId: lesson,
        firstTries: 10,
        matched: passed ? 10 : 3,
        passed: passed,
      );

      setUp(() async {
        for (final lesson in ['ear-s1-m01-01', other]) {
          for (var i = 0; i < 3; i++) {
            await play(at(_now), lesson);
          }
        }
      });

      test('the list is still read', () async {
        final s = at(back);
        expect((await s.weakPoints()).map((p) => p.lessonId), {
          'ear-s1-m01-01',
          other,
        });
        expect((s.fileIsDamaged, s.fileIsNewer), (false, false));
      });

      test('a new result keeps the list and counts as the last one', () async {
        final s = at(back);
        expect(await play(s, other, passed: true), isTrue);
        expect(names(), [EarWeakPointsStore.fileName]);
        expect(s.takeSetAside(), isFalse);
        final all = await s.load();
        expect(all['ear-s1-m01-01']!.map((r) => r.at), [_now, _now, _now]);
        expect(all[other]!.map((r) => r.passed), [false, false, true]);
        expect(all[other]!.any((r) => r.at.isAfter(back)), isFalse);
        expect((await s.weakPoints()).single.lessonId, 'ear-s1-m01-01');
      });

      test('nothing is lost when the clock is right again', () async {
        await play(at(back), other, passed: true);
        final s = at(_now.add(const Duration(hours: 1)));
        await play(s, other);
        final all = await s.load();
        expect(all['ear-s1-m01-01'], hasLength(3));
        expect(all[other]!.map((r) => r.passed), [false, true, false]);
        expect(names(), [EarWeakPointsStore.fileName]);
      });

      test('a damaged file is still set aside', () async {
        final good = _file().readAsStringSync();
        _file().writeAsStringSync(good.replaceFirst(other, 'gtr-x'));
        final s = at(back);
        expect(await s.load(), isEmpty);
        expect(s.fileIsDamaged, isTrue);
        expect(await play(s, other), isTrue);
        final day = back.toIso8601String().substring(0, 10);
        expect(names(), {
          EarWeakPointsStore.fileName,
          '${EarWeakPointsStore.fileName}.corrupt-$day',
          '${EarWeakPointsStore.fileName}.untold', // until a screen told it
        });
        expect(s.takeSetAside(), isTrue);
      });

      test("a newer version's file is left alone", () async {
        final newer = _file().readAsStringSync().replaceFirst(
          '"schemaVersion":1',
          '"schemaVersion":2',
        );
        _file().writeAsStringSync(newer);
        final s = at(back);
        expect(await play(s, other), isFalse);
        expect(s.fileIsNewer, isTrue);
        expect(_file().readAsStringSync(), newer);
        expect(names(), [EarWeakPointsStore.fileName]);
      });
    });

    test('küçük saat sapması (1 dakika) hata sayılmaz', () async {
      final f = _file()..createSync(recursive: true);
      final at = _now.add(const Duration(minutes: 1)).toIso8601String();
      f.writeAsStringSync(
        '{"schemaVersion":1,"records":[{"lessonId":"ear-s1-m01-01","results":'
        '[{"at":"$at","firstTries":10,"matched":3,"passed":false}]}]}',
      );
      expect(await _store().load(), isNotEmpty);
    });
  });

  group('bozuk / okunamayan dosya çökertmez, boş sayılır', () {
    for (final entry in <String, String>{
      'bozuk JSON': '{not json',
      'JSON ama dizi': '[1,2]',
      // Daha yeni sürüm (tamsayı > 1) bozuk değildir ve üstüne yazılmaz
      // (O2-087, test/o2_087_progress_reading_states_test.dart).
      'bilinmeyen şema': '{"schemaVersion":0,"records":[]}',
      'şema yok': '{"records":[]}',
      'yanlış tip': '{"schemaVersion":1,"records":[{"lessonId":3}]}',
      'records dizi değil': '{"schemaVersion":1,"records":"x"}',
      'bozuk tarih':
          '{"schemaVersion":1,"records":[{"lessonId":"ear-a","results":[{"at":"dün","firstTries":10,"matched":3,"passed":false}]}]}',
    }.entries) {
      test(entry.key, () async {
        final f = _file()..createSync(recursive: true);
        f.writeAsStringSync(entry.value);
        final s = _store();
        expect(await s.load(), isEmpty);
        expect(await s.weakPoints(), isEmpty);
        // Sonraki kayıt dosyayı onarır (üstüne yazar); çökme yok.
        expect(await _rec(s, 1, 4), isTrue);
        expect((await s.load()).keys, ['ear-s1-m01-01']);
      });
    }

    test('geçersiz UTF-8', () async {
      final f = _file()..createSync(recursive: true);
      f.writeAsBytesSync([0xff, 0xfe, 0x00]);
      expect(await _store().weakPoints(), isEmpty);
    });

    test('okunamayan yol (dosya yerine klasör) → boş, çökmez', () async {
      Directory(_file().path).createSync(recursive: true);
      final s = _store();
      expect(await s.weakPoints(), isEmpty);
      expect(await _rec(s, 1, 4), isFalse); // yazamaz; fırlatmaz
    });
  });

  group('silme', () {
    test(
      'reset dosyayı ve yarım .tmp dosyasını siler; tekrar güvenli',
      () async {
        final s = _store(account: _alice);
        await _rec(s, 1, 4);
        File('${_file(account: _alice).path}.tmp').writeAsStringSync('{}');
        await s.reset();
        expect(_file(account: _alice).existsSync(), isFalse);
        expect(
          File('${_file(account: _alice).path}.tmp').existsSync(),
          isFalse,
        );
        await s.reset(); // idempotent
      },
    );

    test(
      'cihaz sıfırlama (resetDevice) kayıt dosyasını siler — hesaplı',
      () async {
        final s = _store(account: _alice);
        await _rec(s, 1, 4);
        expect(_file(account: _alice).existsSync(), isTrue);
        await ProgressResetSettingCard.resetDevice(
          _alice,
          directoryProvider: () async => _root,
        );
        expect(_file(account: _alice).existsSync(), isFalse);
      },
    );

    test(
      'cihaz sıfırlama (resetDevice) kayıt dosyasını siler — misafir',
      () async {
        final s = _store();
        await _rec(s, 1, 4);
        expect(_file().existsSync(), isTrue);
        await ProgressResetSettingCard.resetDevice(
          null,
          directoryProvider: () async => _root,
        );
        expect(_file().existsSync(), isFalse);
      },
    );

    test('resetDevice başka hesabın kaydına dokunmaz', () async {
      await _rec(_store(account: _bob), 1, 4);
      await ProgressResetSettingCard.resetDevice(
        _alice,
        directoryProvider: () async => _root,
      );
      expect(_file(account: _bob).existsSync(), isTrue);
    });

    test(
      'hesap silme (deleteAccountData) kayıt dosyasını ve klasörü siler',
      () async {
        final s = _store(account: _alice);
        await _rec(s, 1, 4);
        await _rec(_store(account: _bob), 1, 4);
        expect(_file(account: _alice).existsSync(), isTrue);
        await deleteAccountData(_root, _alice);
        expect(_file(account: _alice).existsSync(), isFalse);
        expect(accountDataDirectory(_root, _alice).existsSync(), isFalse);
        // Silinen hesap bir daha yazamaz (hesap emekli); başka hesap etkilenmez.
        expect(await _rec(s, 2, 4), isFalse);
        expect(_file(account: _bob).existsSync(), isTrue);
      },
    );
  });
}
