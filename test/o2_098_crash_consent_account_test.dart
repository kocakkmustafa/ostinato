import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_data_operations.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/crash_report/account_crash_report_consent.dart';
import 'package:ostinato/app/crash_report/crash_report.dart';
import 'package:ostinato/app/crash_report/crash_report_release.dart';
import 'package:ostinato/app/crash_report/crash_report_restriction.dart';
import 'package:ostinato/app/crash_report/crash_report_setting_card.dart';
import 'package:ostinato/app/crash_report/stored_crash_report_consent.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/recommended_update.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

import 'support/account_delete_fixture.dart';
import 'support/localized_widget_ready.dart';

// O2-098: the yes to crash reports belongs to one signed-in adult, and the
// sender sends one report without the session. The only server is on this
// machine.

/// What the app knows about the account, moved by hand.
class _Account {
  final userId = ValueNotifier<String?>(null);
  final phase = ValueNotifier(MotionIdentityPhase.signedOut);
  String? session;
  String? birth = '1990-01';
  MotionParentalConsent approval = MotionParentalConsent.none;
  Completer<void>? hold;
  bool offline = false;
  int asked = 0;

  Future<MotionAgeStatus> ageStatus() async {
    asked++;
    await hold?.future;
    if (offline) throw const SocketException('offline');
    return MotionAgeStatus(
      declaration: MotionAgeDeclaration.fromJson({
        'birth_year_month': birth,
        'country': 'TR',
        'policy_version': 'x',
      }),
      consent: approval,
    );
  }

  /// In the order of the shared runtime.
  void signIn(String id) {
    session = id;
    userId.value = null;
    phase.value = MotionIdentityPhase.verifying;
    userId.value = id;
    phase.value = MotionIdentityPhase.verified;
  }

  void signOut() {
    session = null;
    userId.value = null;
    phase.value = MotionIdentityPhase.signedOut;
  }

  void loseServer() {
    userId.value = null;
    phase.value = MotionIdentityPhase.unavailable;
  }
}

class _Sender implements CrashReportSender {
  final bodies = <String>[];
  @override
  Future<void> send(Uri e, Map<String, String> h, String body) async =>
      bodies.add(body);
}

/// Lets a test reach a server on this machine only.
class _ThisMachine extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (uri, proxyHost, proxyPort) {
          if (uri.host != '127.0.0.1') throw StateError('EGRESS: $uri');
          return Socket.startConnect(uri.host, uri.port);
        };
}

final _trace = StackTrace.fromString(
  '#0      Foo.bar (package:ostinato/app/foo.dart:12)\n',
);

void main() {
  late Directory root;
  late _Account account;
  final started = <AccountCrashReportConsent>[];

  setUp(() {
    started.clear();
    root = Directory.systemTemp.createTempSync('o2098_');
    account = _Account();
  });
  tearDown(() {
    Process.runSync('chmod', ['-R', 'u+rwx', root.path]);
    root.deleteSync(recursive: true);
  });

  /// A start of the app; the account is followed when [follow] is true.
  AccountCrashReportConsent start({bool follow = true, DateTime? today}) {
    final consent = AccountCrashReportConsent(
      directory: root,
      today: () => today ?? DateTime(2026, 12, 22),
    );
    started.add(consent);
    if (follow) {
      consent.follow(
        userId: account.userId,
        phase: account.phase,
        sessionUserId: () => account.session,
        ageStatus: account.ageStatus,
      );
    }
    return consent;
  }

  File file(String id) => File(
    '${accountDataDirectory(root, id).path}/${FileCrashReportConsent.fileName}',
  );
  Future<void> leaveYes(String id) => FileCrashReportConsent(
    directory: accountDataDirectory(root, id),
  ).write(true);
  Future<void> settled() async {
    for (final consent in started) {
      await consent.cleaned;
    }
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  CrashReporter reporter(
    CrashReportConsent consent,
    CrashReportSender sender, {
    Future<bool> Function()? isRestricted,
  }) => CrashReporter(
    consent: consent,
    isRestricted: isRestricted ?? () => deviceIsRestricted(directory: root),
    sender: sender,
    endpoint: Uri(),
    appVersion: ostinatoAppVersion,
    platform: 'ios',
    deviceToken: newCrashDeviceToken(),
  );

  group('whose yes it is', () {
    test('off at first, on after the yes of an adult, kept at the next start, '
        'off again', () async {
      final sender = _Sender();
      account.signIn(aliceUuid);
      final consent = start();
      final reports = reporter(consent, sender);
      expect(await consent.granted(), isFalse);
      await reports.report(StateError('x'), _trace);
      expect(sender.bodies, isEmpty);

      await consent.write(true);
      await reports.report(StateError('x'), _trace);
      expect(sender.bodies, hasLength(1));
      final next = start();
      await settled();
      expect(await next.granted(), isTrue);

      await next.write(false);
      expect(await next.granted(), isFalse);
      await reporter(next, sender).report(StateError('x'), _trace);
      expect(sender.bodies, hasLength(1));
    });

    test('nobody signed in: no yes, and none can be given', () async {
      final consent = start();
      expect(await consent.mayGrant(), isFalse);
      await expectLater(consent.write(true), throwsStateError);
      expect(await consent.granted(), isFalse);
      expect(root.listSync(), isEmpty);
      expect(account.asked, 0);
    });

    test('the yes of A is no after sign-out, for B, and for A again', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      account.signOut();
      expect(await consent.granted(), isFalse, reason: 'signed out');
      account.signIn(bobUuid);
      expect(await consent.granted(), isFalse, reason: 'another account');
      await settled();
      expect(file(aliceUuid).existsSync(), isFalse);
      account.signOut();
      account.signIn(aliceUuid);
      await settled();
      expect(await consent.granted(), isFalse, reason: 'A signed in again');
      await consent.write(true);
      expect(await consent.granted(), isTrue, reason: 'a new yes counts');
    });

    test('B replaces A without a sign-out in between: no at once, before the '
        'server has confirmed B', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      account.session = bobUuid;
      account.userId.value = null;
      account.phase.value = MotionIdentityPhase.verifying;
      expect(await consent.granted(), isFalse);
      await settled();
      expect(file(aliceUuid).existsSync(), isFalse);
    });

    test('an unreachable server is not a sign-out', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      account.loseServer();
      await settled();
      expect(await consent.granted(), isTrue);
      account.signIn(aliceUuid);
      expect(await consent.granted(), isTrue);
    });

    test('a start without the server keeps the yes of the stored session, '
        'whatever the case of its id', () async {
      await leaveYes(aliceUuid);
      await leaveYes(bobUuid);
      account
        ..session = aliceUuid.toUpperCase()
        ..phase.value = MotionIdentityPhase.unavailable;
      final consent = start();
      await settled();
      expect(await consent.granted(), isTrue);
      expect(file(bobUuid).existsSync(), isFalse);
    });

    test('the session ended while the app was closed, or the app stopped '
        'before the file was deleted: gone at the next start', () async {
      await leaveYes(aliceUuid);
      final consent = start();
      await settled();
      expect(await consent.granted(), isFalse);
      expect(file(aliceUuid).existsSync(), isFalse);
    });

    test('the file cannot be deleted: no for A and B, and still no when A '
        'signs in again and the app starts again', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      final folder = file(aliceUuid).parent.path;
      Process.runSync('chmod', ['555', folder]);
      account
        ..signOut()
        ..signIn(bobUuid);
      expect(await consent.granted(), isFalse);
      await settled();
      expect(file(aliceUuid).existsSync(), isTrue, reason: 'control');
      account
        ..signOut()
        ..signIn(aliceUuid);
      expect(await consent.granted(), isFalse);
      await settled();
      final next = start();
      await settled();
      expect(await next.granted(), isFalse);
    });

    test('an old yes of B on this device is deleted when B follows A, and '
        'stays no at the next start', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await settled();
      await leaveYes(bobUuid);
      account.signIn(bobUuid);
      await settled();
      expect(await consent.granted(), isFalse);
      expect(file(bobUuid).existsSync(), isFalse);
      final next = start();
      await settled();
      expect(await next.granted(), isFalse);
    });

    test('nothing can be written: off counts at once and says that it was not '
        'saved', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      Process.runSync('chmod', ['444', file(aliceUuid).path]);
      Process.runSync('chmod', ['555', file(aliceUuid).parent.path]);
      final off = expectLater(consent.write(false), throwsStateError);
      expect(await consent.granted(), isFalse, reason: 'at the tap');
      await off;
      expect(await consent.granted(), isFalse);
    });

    test('a sign-out at any moment of the first yes leaves no yes', () async {
      for (var i = 0; i < 40; i++) {
        account.signIn(aliceUuid);
        final consent = start();
        final writing = consent.write(true).then((_) {}, onError: (_) {});
        await Future<void>.delayed(Duration(microseconds: 150 * i));
        account
          ..signOut()
          ..signIn(aliceUuid);
        await writing;
        await settled();
        expect(await consent.granted(), isFalse, reason: '$i, this run');
        final next = start();
        await settled();
        expect(await next.granted(), isFalse, reason: '$i, next start');
        final accounts = Directory('${root.path}/accounts');
        if (accounts.existsSync()) accounts.deleteSync(recursive: true);
      }
    });

    test('a sign-out during the age question stores nothing', () async {
      account
        ..signIn(aliceUuid)
        ..hold = Completer<void>();
      final consent = start();
      final writing = expectLater(consent.write(true), throwsStateError);
      await settled();
      account
        ..signOut()
        ..signIn(aliceUuid)
        ..hold!.complete();
      await writing;
      await settled();
      expect(file(aliceUuid).existsSync(), isFalse);
      expect(await consent.granted(), isFalse);
    });

    test('a sign-out before a yes reaches its file stores nothing', () async {
      account.signIn(aliceUuid);
      final consent = start();
      final busy = Completer<void>();
      final other = AccountDataOperations(
        () async => accountDataDirectory(root, aliceUuid),
      ).run((_) => busy.future);
      final writing = expectLater(consent.write(true), throwsStateError);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      account.signOut();
      busy.complete();
      await other;
      await writing;
      await settled();
      expect(file(aliceUuid).existsSync(), isFalse);
    });

    test(
      'taking it back does not wait for the files of another account',
      () async {
        await leaveYes(bobUuid);
        final busy = Completer<void>();
        final other = AccountDataOperations(
          () async => accountDataDirectory(root, bobUuid),
        ).run((_) => busy.future);
        await leaveYes(aliceUuid);
        account.signIn(aliceUuid);
        final consent = start();
        expect(await consent.granted(), isTrue, reason: 'control');
        await consent.write(false);
        expect(file(aliceUuid).existsSync(), isFalse);
        busy.complete();
        await other;
      },
    );

    test('a yes of B right after the change survives the clean-up', () async {
      await leaveYes(bobUuid);
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      account
        ..signOut()
        ..signIn(bobUuid);
      await consent.write(true);
      await settled();
      expect(await consent.granted(), isTrue);
      expect(file(aliceUuid).existsSync(), isFalse);
    });

    test('on, then off before the age is read: stays off', () async {
      account
        ..signIn(aliceUuid)
        ..hold = Completer<void>();
      final consent = start();
      final first = expectLater(consent.write(true), throwsStateError);
      await consent.write(false);
      account.hold!.complete();
      await first;
      expect(await consent.granted(), isFalse);
    });

    test('before it is known who is signed in, a file alone is a no', () async {
      await leaveYes(aliceUuid);
      final consent = start(follow: false);
      expect(await consent.granted(), isFalse);
      expect(await consent.mayGrant(), isFalse);
    });

    test('deleting the account deletes the choice', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      await deleteAccountData(root, aliceUuid);
      expect(file(aliceUuid).existsSync(), isFalse);
      expect(await consent.granted(), isFalse);
    });
  });

  group('who may say yes', () {
    Future<bool> may(String? birth, {DateTime? today}) {
      account
        ..birth = birth
        ..signIn(aliceUuid);
      return start(today: today).mayGrant();
    }

    test('an adult may; 17, the month of the 18th birthday and an undeclared '
        'age may not', () async {
      expect(await may('1990-01'), isTrue);
      expect(await may('2009-06'), isFalse);
      expect(await may('2008-12'), isFalse, reason: 'born this month');
      expect(await may('2008-12', today: DateTime(2027)), isTrue);
      expect(await may(null), isFalse);
      await expectLater(start().write(true), throwsStateError);
    });

    test('a parental approval that waits or was refused is a no', () async {
      for (final state in MotionParentalConsent.values) {
        account.approval = state;
        expect(
          await may('1990-01'),
          state == MotionParentalConsent.none ||
              state == MotionParentalConsent.approved,
          reason: '$state',
        );
      }
    });

    test('off, then on without a connection: the old yes is gone', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      final busy = Completer<void>();
      final other = AccountDataOperations(
        () async => accountDataDirectory(root, aliceUuid),
      ).run((_) => busy.future);
      account.offline = true;
      final off = consent.write(false);
      await expectLater(consent.write(true), throwsStateError);
      busy.complete();
      await other;
      await off;
      expect(file(aliceUuid).existsSync(), isFalse);
    });

    test('the age of one account is no answer for the next', () async {
      account
        ..signIn(aliceUuid)
        ..hold = Completer<void>();
      final consent = start();
      final asked = consent.mayGrant();
      while (account.asked == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      account
        ..signOut()
        ..signIn(bobUuid)
        ..hold!.complete();
      expect(await asked, isFalse);
    });

    test('offline: no yes, but a yes can be taken back', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      account.offline = true;
      expect(await consent.mayGrant(), isFalse);
      await consent.write(false);
      expect(await consent.granted(), isFalse);
      await expectLater(consent.write(true), throwsStateError);
    });

    test('a restricted device with an adult signed in: no yes, no report, '
        'also with a damaged wait file', () async {
      final sender = _Sender();
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      final wait = File('${root.path}/ostinato.parental_consent_token.v1.json')
        ..writeAsStringSync('{broken');
      expect(await deviceIsRestricted(directory: root), isTrue);
      expect(await consent.mayGrant(), isFalse);
      await reporter(consent, sender).report(StateError('x'), _trace);
      expect(sender.bodies, isEmpty);
      wait.deleteSync();
      expect(await consent.mayGrant(), isTrue, reason: 'control');
      await AgeGateStore(directory: root).markBlocked();
      expect(await consent.mayGrant(), isFalse);
    });
  });

  test('with the shared account runtime: yes, sign-out, sign-in', () async {
    final f = await AccountDeleteFixture.create(supportRoot: root);
    addTearDown(f.close);
    final consent = AccountCrashReportConsent(directory: root)
      ..follow(
        userId: f.runtime.userId,
        phase: f.runtime.phase,
        sessionUserId: () => f.runtime.account.currentUser?.id,
        ageStatus: f.runtime.account.ageStatus,
      );
    started.add(consent);
    await consent.write(true);
    expect(await consent.granted(), isTrue);
    await f.runtime.refreshIdentity();
    expect(await consent.granted(), isTrue, reason: 'the same session');

    await f.signOut();
    await settled();
    expect(await consent.granted(), isFalse);
    expect(file(aliceUuid).existsSync(), isFalse);

    await f.signIn(aliceUuid, 'A-session2');
    await settled();
    expect(f.runtime.userId.value, aliceUuid, reason: 'control');
    expect(await consent.granted(), isFalse);
  });

  group('the report', () {
    test('holds exactly the fields of the server list', () async {
      final sender = _Sender();
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      await reporter(consent, sender).report(StateError('x'), _trace);
      final body = jsonDecode(sender.bodies.single) as Map<String, dynamic>;
      // Core `_shared/motion_observation_fields.v1.json`: common and crash.
      expect(body.keys.toSet(), {
        'appId',
        'appVersion',
        'deviceToken',
        'kind',
        'permission',
        'platform',
        'errorClass',
        'frames',
      });
      expect(body['permission'], 'adult_crash_v1');
      expect(
        body['appVersion'],
        matches(r'^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(\+[0-9]{1,5})?$'),
      );
      expect(body['frames'], [
        {'file': 'package:ostinato/app/foo.dart', 'line': 12, 'fn': 'Foo.bar'},
      ]);
      expect(sender.bodies.single, isNot(contains(aliceUuid)));
    });

    List<String> names(Iterable<String> fns) => [
      for (final f in CrashReportFilter.frames(
        StackTrace.fromString(
          [
            for (final fn in fns) '#0      $fn (package:ostinato/a.dart:1:1)',
          ].join('\n'),
        ),
      ))
        f['fn']! as String,
    ];

    test('keeps real Dart names and drops what the server refuses', () {
      const real = [
        'new Pitch',
        'new Pitch.fromHz',
        '_StageState._start.<anonymous closure>',
        'main.<anonymous closure>.<anonymous closure>',
        'Mp3Reader.read',
        'PracticeProgressControllerState.build',
      ];
      expect(names(real), real);
      expect(
        names([
          'user.5550001234',
          'call_555-000.12_34',
          'at_10.0.0.12',
          'x_00000000_0000_4000',
          'a1' * 8,
          'Anna Example',
          'new Anna Example',
          'x' * 81,
        ]),
        isEmpty,
      );
    });

    test(
      'drops a file or line the server refuses, with or without a column',
      () {
        final kept = CrashReportFilter.frames(
          StackTrace.fromString('''
#0      a (package:ostinato/a.dart:99999)
#1      b (package:ostinato/a.dart:7:3)
#2      c (package:ostinato/a.dart:100000)
#3      d (package:ostinato/a5550001234.dart:1)
#4      e (package:ostinato/a.dart)
<asynchronous suspension>
#5      f (package:ostinato_other/a.dart:1)
'''),
        );
        expect(kept.map((f) => (f['fn'], f['line'])), [('a', 99999), ('b', 7)]);
      },
    );

    test('a burst of errors sends five', () async {
      final sender = _Sender();
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      final reports = reporter(consent, sender);
      await Future.wait([
        for (var i = 0; i < 12; i++) reports.report(StateError('x'), _trace),
      ]);
      expect(sender.bodies, hasLength(5));
    });

    test('signed out while the restriction is read: not sent', () async {
      final sender = _Sender();
      final reading = Completer<bool>();
      account.signIn(aliceUuid);
      final consent = start();
      await consent.write(true);
      final report = reporter(
        consent,
        sender,
        isRestricted: () => reading.future,
      ).report(StateError('x'), _trace);
      await settled();
      account.signOut();
      reading.complete(false);
      await report;
      expect(sender.bodies, isEmpty);
    });
  });

  group('the sender', () {
    late HttpServer server;
    late List<(HttpRequest, String)> requests;
    late FutureOr<void> Function(HttpRequest) answer;

    setUp(() async {
      requests = [];
      answer = (r) => r.response.statusCode = 204;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        requests.add((r, await utf8.decodeStream(r)));
        try {
          await answer(r);
          await r.response.close();
        } on Object {
          // The client is gone.
        }
      });
    });
    tearDown(() => server.close(force: true));

    CrashReporter release({
      bool configured = true,
      String? url,
      String key = 'public-test-key',
    }) => buildReleaseCrashReporter(
      senderConfigured: configured,
      url: url ?? 'http://127.0.0.1:${server.port}',
      publishableKey: key,
      storedConsent: const _Yes(),
      isRestricted: () async => false,
      appVersion: ostinatoAppVersion,
      platform: 'android',
      deviceToken: newCrashDeviceToken(),
    );
    Future<void> onThisMachine(Future<void> Function() body) =>
        HttpOverrides.runWithHttpOverrides(body, _ThisMachine());

    test('one request to the right address with the public key only', () async {
      await onThisMachine(() => release().report(StateError('x'), _trace));
      final (request, body) = requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/functions/v1/motion-observe');
      expect(request.uri.hasQuery, isFalse);
      expect(request.headers.value('apikey'), 'public-test-key');
      expect(request.headers.contentType?.mimeType, 'application/json');
      expect((jsonDecode(body) as Map)['errorClass'], 'StateError');
      // No session, no cookie, nothing about the device.
      final names = <String>{};
      request.headers.forEach((name, _) => names.add(name));
      expect(names, {
        'accept-encoding',
        'apikey',
        'content-length',
        'content-type',
        'host',
        'user-agent',
        'x-client-info',
      });
    });

    test('a refusal, a limit, a failure, a move and a cut: silent, one try '
        'each', () async {
      for (final status in [400, 429, 503, 307]) {
        requests.clear();
        answer = (r) {
          r.response
            ..statusCode = status
            ..headers.contentType = ContentType.json
            ..headers.set('location', '/elsewhere')
            ..write('{"error":"x"}');
        };
        await onThisMachine(() => release().report(StateError('x'), _trace));
        expect(requests, hasLength(1), reason: '$status');
      }
      requests.clear();
      answer = (r) async =>
          (await r.response.detachSocket(writeHeaders: false)).destroy();
      await onThisMachine(() => release().report(StateError('x'), _trace));
      expect(requests, hasLength(1), reason: 'cut');
    });

    test('no answer: cut off after the time limit', () async {
      final gone = Completer<void>();
      void close([Object? _]) => gone.isCompleted ? null : gone.complete();
      answer = (r) async {
        final socket = await r.response.detachSocket(writeHeaders: false);
        socket.listen((_) {}, onDone: close, onError: close);
        await gone.future;
        socket.destroy();
      };
      final clock = Stopwatch()..start();
      await onThisMachine(
        () => expectLater(
          const FunctionCrashReportSender(timeout: Duration(seconds: 1)).send(
            Uri.parse('http://127.0.0.1:${server.port}/f/observe'),
            const {},
            '{}',
          ),
          throwsException,
        ),
      );
      expect(clock.elapsed, lessThan(const Duration(seconds: 10)));
      // The request is closed, not left behind.
      await gone.future.timeout(const Duration(seconds: 10));
    });

    test('stopped while it waits (O2-131: switched off): closed at '
        'once', () async {
      final arrived = Completer<void>();
      final gone = Completer<void>();
      final stop = Completer<void>();
      void close([Object? _]) => gone.isCompleted ? null : gone.complete();
      answer = (r) async {
        final socket = await r.response.detachSocket(writeHeaders: false);
        socket.listen((_) {}, onDone: close, onError: close);
        arrived.complete();
        await gone.future;
        socket.destroy();
      };
      await onThisMachine(() async {
        final sent = expectLater(
          FunctionCrashReportSender(
            timeout: const Duration(minutes: 5),
            stop: () => stop.future,
          ).send(
            Uri.parse('http://127.0.0.1:${server.port}/f/observe'),
            const {},
            '{}',
          ),
          throwsException,
        );
        await arrived.future;
        stop.complete();
        await sent;
      });
      await gone.future.timeout(const Duration(seconds: 10));
    });

    test('closed flag, no key or an unsafe address: no request, and the '
        'consent is no', () async {
      for (final closed in [
        release(configured: false),
        release(key: ''),
        release(url: ''),
        release(url: 'http://example.invalid'),
      ]) {
        await onThisMachine(() => closed.report(StateError('x'), _trace));
        expect(await closed.consent.granted(), isFalse);
        expect(closed.sender, isA<NoNetworkCrashReportSender>());
      }
      expect(requests, isEmpty);
      expect(
        release(url: 'https://motion.example.invalid').endpoint.toString(),
        'https://motion.example.invalid/functions/v1/motion-observe',
      );
    });
  });

  group('settings row', () {
    // The first test does not wait for a row. A catalog load that it leaves
    // unfinished would never end for the tests after it.
    setUpAll(prepareRootTranslations);

    Finder row() => find.byKey(const Key('settings-crash-report'));
    Finder sw() => find.byKey(const Key('settings-crash-report-switch'));

    Future<void> show(WidgetTester t, _Choice choice) async {
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CrashReportSettingCard(
                choice: choice,
                isRestricted: () async => false,
              ),
            ),
          ),
        ),
      );
      if (choice.may || choice.stored) {
        await waitForLocalizedFixture(
          t,
          languageTag: 'en',
          anchor: row(),
          reason: 'crash report row',
        );
      }
      await t.pumpAndSettle();
    }

    testWidgets('absent for whoever may not say yes', (t) async {
      final choice = _Choice(may: false);
      await show(t, choice);
      expect(choice.asked, 1, reason: 'control: the card was built');
      expect(row(), findsNothing);
    });

    testWidgets('shown while it is on, without an age question, and can be '
        'switched off', (t) async {
      final choice = _Choice(may: false, stored: true);
      await show(t, choice);
      expect(choice.asked, 0);
      expect(find.textContaining('18 or older'), findsOneWidget);
      await t.tap(sw());
      await t.pumpAndSettle();
      expect(choice.stored, isFalse);
      expect(t.widget<Switch>(sw()).value, isFalse);
    });

    testWidgets('a late failure of an earlier tap changes nothing', (t) async {
      final choice = _Choice();
      await show(t, choice);
      final slow = choice.slow = Completer<void>();
      await t.tap(sw());
      await t.pump();
      choice.slow = null;
      await t.tap(sw());
      await t.pumpAndSettle();
      slow.completeError(StateError('superseded'));
      await t.pumpAndSettle();
      expect(t.widget<Switch>(sw()).value, isFalse);
      expect(
        find.descendant(of: row(), matching: find.byType(Text)),
        findsNWidgets(3),
        reason: 'title, body, who; no error line',
      );
    });

    testWidgets('settings takes the choice of the app; without one there is '
        'no row', (t) async {
      final repo = (await t.runAsync(ContentRepository.load))!;
      final cues = (await t.runAsync(CueTextResolver.load))!;
      t.view.physicalSize = const Size(390, 2800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const screen = MaterialApp(
        home: SettingsScreen(
          crashReportRowVisible: true,
          crashReportRestricted: _unrestricted,
        ),
      );
      Widget app(Widget child) =>
          ContentRepositoryScope(repo: repo, cueText: cues, child: child);

      await t.pumpWidget(app(screen));
      await t.pumpAndSettle();
      expect(row(), findsNothing);
      await t.pumpWidget(
        app(CrashReportScope(choice: _Choice(), child: screen)),
      );
      await t.pumpAndSettle();
      expect(row(), findsOneWidget);
      await t.pumpWidget(
        app(CrashReportScope(choice: _Choice(), child: screen)),
      );
      expect(row(), findsOneWidget);
    });
  });
}

Future<bool> _unrestricted() async => false;

class _Yes implements CrashReportConsent {
  const _Yes();
  @override
  Future<bool> granted() async => true;
}

class _Choice implements CrashReportChoice {
  _Choice({this.may = true, this.stored = false});
  final bool may;
  bool stored;
  int asked = 0;
  Completer<void>? slow;

  @override
  Future<bool> granted() async => stored;
  @override
  Future<bool> mayGrant() async {
    asked++;
    return may;
  }

  @override
  Future<void> write(bool value) async {
    await slow?.future;
    stored = value;
  }
}
