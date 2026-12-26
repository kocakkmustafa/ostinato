// O2-057: a sound that closes slowly is not a sound that failed to close.
//
// Seen on the iOS 27 simulator (2026-12-24, Mac at load 200 to 580): the clip
// of the first tap-along ended, the audio session took 8.5 to 14.8 s to close,
// and the app gave up after 2 s. It showed "Audio shutdown could not be
// confirmed", threw the first run away and stayed closed although the native
// side had finished by itself.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/audio/practice_audio_root.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart' show loadRealFonts;

const _ms20 = Duration(milliseconds: 20);
const _blocked = PracticeAudioLeasePhase.blockedUnconfirmed;
const _recover = Key('ostinato-audio-root-recover');

/// A native side whose close goes on until [closing] is set to false.
final class _Slow {
  _Slow() {
    port.stop = () async => closing = closes;
    port.closingInFlight = () => closing;
    // The isolate has one owner: free it, also after a failed expectation.
    addTearDown(() async {
      closing = closes = false;
      port.clear = null;
      port.engineGeneration = 1;
      if (lease.phase == _blocked) await lease.recover();
    });
  }
  final port = FakePracticeAudioPort();

  /// Whether a stop is slow at all.
  bool closes = true;
  bool closing = false;

  late final lease = PracticeAudioLease(
    port: port,
    operationTimeout: const Duration(milliseconds: 60),
    closeSettle: const Duration(milliseconds: 100),
    closeSettlePoll: _ms20,
    lateClosePoll: _ms20,
  );

  /// A clip that ended while its close takes longer than the app waits.
  Future<void> endClip(WidgetTester tester) async {
    final opened = await _take(tester, acquire());
    expect(opened.status, PracticeAudioAcquireStatus.acquired);
    expect(
      await _take(tester, lease.release(opened.ticket!)),
      PracticeAudioReleaseStatus.blockedUnconfirmed,
    );
    expect(lease.phase, _blocked);
  }

  Future<PracticeAudioAcquireResult> acquire() => lease.acquire(
    PracticeAudioSide.output,
    context: lease.captureContext(),
    assetId: 'clip',
  );
}

/// Time passes only here and in [_take], on the test's own clock. In real time
/// a machine that stood still for a moment let the app's polls and the steps of
/// the test overtake each other.
Future<void> _wait(WidgetTester tester, [int ms = 150]) =>
    tester.pump(Duration(milliseconds: ms));

/// The answer of [result], with as much time as the app takes for it, in steps
/// of 10 ms and at least one: shorter than the 20 ms between two polls.
Future<T> _take<T>(WidgetTester tester, Future<T> result) async {
  var done = false;
  // Only looks whether it is there; an error comes out of the return below.
  unawaited(
    result.then<void>(
      (_) => done = true,
      onError: (Object _, StackTrace _) => done = true,
    ),
  );
  for (var i = 0; i < 100 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(done, isTrue, reason: 'no answer after 1 s of the test clock');
  return result;
}

/// The output side of ios/Runner/PracticeAudioArbiter.swift behind the real
/// channel adapter: exact contexts, a revision for every change, and a retry
/// that keeps "retry required" until the new stop is done.
final class _Native {
  _Native() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, _answer);
    addTearDown(() async {
      stopFails = false;
      finish();
      for (var i = 0; i < 3 && lease.phase == _blocked; i++) {
        await lease.recover();
        finish();
      }
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null);
    });
  }
  static const _channel = MethodChannel(
    'com.yulalab.ostinato/practice_audio_v1',
  );
  int context = 0, revision = 0, lost = 0;
  String phase = 'clear';
  Object? leaseId;
  bool retry = false, stopFails = false;

  late final lease = PracticeAudioLease(
    port: NativeAudioArbiterChannel(),
    closeSettle: const Duration(milliseconds: 100),
    closeSettlePoll: _ms20,
    lateClosePoll: _ms20,
  );

  /// The worker's answer on the main thread.
  void finish() {
    if (phase != 'closing') return;
    phase = stopFails ? 'unconfirmedQuiescent' : 'clear';
    retry = stopFails;
    if (!stopFails) leaseId = null;
    ++revision;
  }

  /// UIApplication.didEnterBackground: native closes, Dart hears it later.
  void background() {
    ++context;
    ++revision;
  }

  void stop() {
    if (phase == 'clear' || phase == 'closing') return;
    phase = 'closing';
    ++revision;
  }

  Map<String, Object?> get _state => {
    'schemaVersion': 1,
    'ownerToken': 'a' * 32,
    'engineGeneration': 1,
    'contextGeneration': context,
    'stateRevision': revision,
    'activeSide': leaseId == null ? null : 'output',
    'activeLeaseGeneration': leaseId == null ? null : 1,
    'inputPhase': 'clear',
    'outputPhase': phase,
    'inputReleased': true,
    'outputReleased': phase == 'clear',
    'sessionReleased': phase == 'clear',
    'nativeOperationInFlight': phase == 'closing',
    'requiresExplicitRetry': retry,
    'allClear': phase == 'clear',
  };

  Map<String, Object?> get _receipt => {
    'status': phase == 'clear'
        ? 'closed'
        : phase == 'closing'
        ? 'pending'
        : 'blocked',
    'snapshot': _state,
  };

  Future<Object?> _answer(MethodCall call) async {
    final args = call.arguments is Map ? call.arguments as Map : const {};
    switch (call.method) {
      case 'bind':
        return {
          for (final k in [
            'schemaVersion',
            'ownerToken',
            'engineGeneration',
            'contextGeneration',
            'stateRevision',
          ])
            k: _state[k],
        };
      case 'readAllAudioState':
        return _state;
      case 'stageReference':
        return {'assetId': 'ref-1'};
      case 'reserve':
        leaseId = args['leaseId'];
        phase = 'reserved';
      case 'startOutput':
        phase = 'playing';
      case 'closeAll':
        stop();
        return _receipt;
      case 'fenceContext':
        if (lost > 0) {
          --lost;
          throw PlatformException(code: 'lost');
        }
        if (args['contextGeneration'] != context) {
          throw PlatformException(code: 'stale_audio_context');
        }
        ++context;
        ++revision;
        stop();
        return {
          ..._receipt,
          'contextGeneration': context,
          'stateRevision': revision,
        };
      case 'recoverAll':
        if (args['expectedStateRevision'] != revision) {
          throw PlatformException(code: 'stale_audio_state');
        }
        if (phase == 'unconfirmedQuiescent') stop();
        if (phase == 'clear') ++revision;
        return _receipt;
    }
    return {
      'status': phase,
      'leaseId': leaseId,
      'leaseGeneration': 1,
      'stateRevision': ++revision,
    };
  }

  Future<PracticeAudioTicket> play(WidgetTester tester) async {
    // The app fences once when it is built; that also reads the first state.
    expect(
      await _take(tester, fence()),
      PracticeAudioReleaseStatus.confirmedClosed,
    );
    await _take(
      tester,
      (lease.port as NativeAudioArbiterChannel).stageReference(
        Float32List(1),
        44100,
      ),
    );
    final opened = await _take(
      tester,
      lease.acquire(
        PracticeAudioSide.output,
        context: lease.captureContext(),
        assetId: 'ref-1',
      ),
    );
    expect(opened.status, PracticeAudioAcquireStatus.acquired);
    return opened.ticket!;
  }

  Future<PracticeAudioReleaseStatus> fence([
    PracticeAudioInvalidationReason reason =
        PracticeAudioInvalidationReason.routeChange,
  ]) => lease.invalidateAndFence(reason);

  /// After it all, the next clip plays and the next screen opens.
  Future<void> works(WidgetTester tester) async {
    expect(lease.phase, PracticeAudioLeasePhase.idle);
    final ticket = await play(tester);
    final closed = lease.release(ticket);
    await _wait(tester, 30);
    finish();
    expect(
      await _take(tester, closed),
      PracticeAudioReleaseStatus.confirmedClosed,
    );
  }
}

/// A learner's place in the app, lost when the screen is thrown away.
class _Place extends StatefulWidget {
  const _Place();
  @override
  State<_Place> createState() => _PlaceState();
}

class _PlaceState extends State<_Place> {
  int step = 0;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => ++step),
    child: Text('step $step'),
  );
}

void main() {
  group('lease', () {
    testWidgets('a slow close clears by itself once native has closed', (
      tester,
    ) async {
      final slow = _Slow();
      await slow.endClip(tester);
      var told = 0;
      slow.lease.onLateCloseEnded = () => ++told;

      // Nothing sounds while the old sound is still closing.
      await _wait(tester);
      expect(slow.lease.closingLate, isTrue);
      expect(
        (await _take(tester, slow.acquire())).status,
        PracticeAudioAcquireStatus.blockedUnconfirmed,
      );
      expect(told, 0);

      final closes = slow.port.closeCalls;
      slow.closing = false;
      await _wait(tester);
      expect(slow.lease.phase, PracticeAudioLeasePhase.idle);
      expect(slow.lease.closingLate, isFalse);
      expect(told, 1);
      expect(slow.port.closeCalls, closes, reason: 'it only reads');

      slow.closes = false;
      final next = await _take(tester, slow.acquire());
      expect(next.status, PracticeAudioAcquireStatus.acquired);
      expect(
        await _take(tester, slow.lease.release(next.ticket!)),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
    });

    testWidgets('a slow close that fails after all waits for the learner', (
      tester,
    ) async {
      final slow = _Slow();
      await slow.endClip(tester);
      var told = 0;
      slow.lease.onLateCloseEnded = () => ++told;
      slow.port.requireExplicitRetryWithoutLeaseForTest();
      slow.closing = false;
      await _wait(tester);
      expect(slow.lease.phase, _blocked);
      expect(slow.lease.closingLate, isFalse);
      expect(told, 1);
      expect(
        await _take(tester, slow.lease.recover()),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
    });

    testWidgets('an unreadable state ends the waiting, not the block', (
      tester,
    ) async {
      final slow = _Slow();
      await slow.endClip(tester);
      slow.port.clear = () async => throw StateError('no answer');
      await _wait(tester);
      expect(slow.lease.closingLate, isFalse);
      slow
        ..port.clear = null
        ..closing = false
        ..closes = false;
      await _wait(tester);
      expect(slow.lease.phase, _blocked);
      expect(
        await _take(tester, slow.lease.recover()),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
    });

    testWidgets('another native owner is no proof for the slow close', (
      tester,
    ) async {
      final slow = _Slow();
      await slow.endClip(tester);
      slow.port.replaceEngineForTest();
      slow.closing = false;
      await _wait(tester);
      expect(slow.lease.phase, _blocked);
      expect(slow.lease.closingLate, isFalse);
      slow.closes = false;
      expect(
        await _take(tester, slow.lease.recover()),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
    });

    testWidgets('a state that is read late is waited for, one at a time', (
      tester,
    ) async {
      final slow = _Slow();
      await slow.endClip(tester);
      final held = Completer<bool>();
      var reads = 0;
      slow.port.clear = () {
        ++reads;
        return held.future;
      };
      await _wait(tester, 250);
      expect(reads, 1);
      expect(slow.lease.closingLate, isTrue);
      expect(
        await _take(tester, slow.lease.recover()),
        PracticeAudioReleaseStatus.pendingNative,
      );
      slow.port.clear = null;
      slow.closing = false;
      held.complete(true);
      await _wait(tester);
      expect(slow.lease.phase, PracticeAudioLeasePhase.idle);
    });

    testWidgets('retry during a slow close waits for that close', (
      tester,
    ) async {
      final slow = _Slow();
      await slow.endClip(tester);
      final closes = slow.port.closeCalls;
      expect(
        await _take(tester, slow.lease.recover()),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
      final retry = slow.lease.recover();
      Timer(const Duration(milliseconds: 40), () => slow.closing = false);
      expect(
        await _take(tester, retry),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
      expect(slow.port.closeCalls, closes);
      expect(slow.lease.phase, PracticeAudioLeasePhase.idle);
      // Two loops followed this close; the other one runs out as well.
      await _wait(tester);
    });

    testWidgets('one retry is enough when the closing takes its time', (
      tester,
    ) async {
      final slow = _Slow()..closes = false;
      slow.port.requireExplicitRetryWithoutLeaseForTest();
      expect(
        await _take(
          tester,
          slow.lease.invalidateAndFence(
            PracticeAudioInvalidationReason.routeChange,
          ),
        ),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
      expect(slow.lease.closingLate, isFalse);
      // The retry starts the native close again; its receipt is still open.
      slow.closing = true;
      Timer(const Duration(milliseconds: 40), () => slow.closing = false);
      expect(
        await _take(tester, slow.lease.recover()),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
    });

    testWidgets('a slow close behind a screen change clears by itself', (
      tester,
    ) async {
      final slow = _Slow();
      expect((await _take(tester, slow.acquire())).ticket, isNotNull);
      expect(
        await _take(
          tester,
          slow.lease.invalidateAndFence(
            PracticeAudioInvalidationReason.routeChange,
          ),
        ),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
      // A second change while the first one is still closing.
      expect(
        await _take(
          tester,
          slow.lease.invalidateAndFence(
            PracticeAudioInvalidationReason.background,
          ),
        ),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
      expect(slow.lease.closingLate, isTrue);
      slow.closing = false;
      await _wait(tester);
      expect(slow.lease.phase, PracticeAudioLeasePhase.idle);
    });

    // No slow phone needed: the clip has just ended, its close takes the usual
    // moment, and the learner is already on the way to the next screen.
    testWidgets('a screen change during a quick close does not block', (
      tester,
    ) async {
      final slow = _Slow();
      final ticket = (await _take(tester, slow.acquire())).ticket!;
      final closed = slow.lease.release(ticket);
      await _wait(tester, 10);
      Timer(const Duration(milliseconds: 40), () => slow.closing = false);
      final fenced = slow.lease.invalidateAndFence(
        PracticeAudioInvalidationReason.routeChange,
      );
      expect(
        await _take(tester, closed),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
      expect(
        await _take(tester, fenced),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
      expect(slow.lease.phase, PracticeAudioLeasePhase.idle);
    });
  });

  group('with the real channel', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    testWidgets('a slow close clears by itself and the next clip plays', (
      tester,
    ) async {
      final native = _Native();
      final ticket = await native.play(tester);
      expect(
        await _take(tester, native.lease.release(ticket)),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
      native.finish();
      await _wait(tester);
      await native.works(tester);
    });

    testWidgets('to the background during a slow close: still only slow', (
      tester,
    ) async {
      final native = _Native();
      final ticket = await native.play(tester);
      await _take(tester, native.lease.release(ticket));
      native.background();
      expect(
        await _take(
          tester,
          native.fence(PracticeAudioInvalidationReason.background),
        ),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
      expect(native.lease.closingLate, isTrue);
      native.finish();
      await _wait(tester);
      await native.works(tester);
    });

    testWidgets('to the background during a usual close: no block at all', (
      tester,
    ) async {
      final native = _Native();
      final closed = native.lease.release(await native.play(tester));
      await _wait(tester, 10);
      native.background();
      final fenced = native.fence(PracticeAudioInvalidationReason.background);
      await _wait(tester, 30);
      native.finish();
      expect(
        await _take(tester, fenced),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
      expect(
        await _take(tester, closed),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
      await native.works(tester);
    });

    for (final (name, ms, first) in [
      ('usual', 30, PracticeAudioReleaseStatus.confirmedClosed),
      ('slow', 180, PracticeAudioReleaseStatus.blockedUnconfirmed),
    ]) {
      testWidgets('a stop that failed: one retry is enough, $name', (
        tester,
      ) async {
        final native = _Native()..stopFails = true;
        final closed = native.lease.release(await native.play(tester));
        await _wait(tester, 30);
        native.finish();
        expect(
          await _take(tester, closed),
          PracticeAudioReleaseStatus.blockedUnconfirmed,
        );
        expect(native.lease.closingLate, isFalse);
        await _wait(tester);
        expect(native.lease.phase, _blocked, reason: 'waits for the learner');
        native.stopFails = false;
        final retry = native.lease.recover();
        Timer(Duration(milliseconds: ms), native.finish);
        expect(await _take(tester, retry), first);
        await _wait(tester, 250);
        await native.works(tester);
      });
    }

    testWidgets('a lost screen change: the retry frees the next one as well', (
      tester,
    ) async {
      final native = _Native();
      await native.play(tester);
      native.lost = 1;
      expect(
        await _take(tester, native.fence()),
        PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
      expect(native.lease.closingLate, isFalse);
      native
        ..background()
        ..stop();
      final retry = native.lease.recover();
      Timer(const Duration(milliseconds: 40), native.finish);
      expect(
        await _take(tester, retry),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
      await native.works(tester);
    });
  });

  group('app', () {
    late PracticeAudioRootOwner owner;
    late PracticeAudioTicket ticket;

    /// The root rebuilds after the frame in which it was told, and the page
    /// loads its texts first.
    Future<void> shown(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      await tester.pump();
    }

    Future<void> endClip(
      WidgetTester tester,
      PracticeAudioLease lease, {
      String clip = 'clip',
      Future<void> Function()? ready,
      VoidCallback? closing,
    }) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final user = ValueNotifier<String?>(null);
      final phase = ValueNotifier(MotionIdentityPhase.signedOut);
      addTearDown(user.dispose);
      addTearDown(phase.dispose);
      await tester.pumpWidget(
        OstinatoAudioRoot(
          userId: user,
          phase: phase,
          testLease: lease,
          allowTestAcquisition: true,
          onTestOwnerCreated: (created) => owner = created,
          builder: (host) => host.wrap(
            builder: (observer) => MaterialApp(
              navigatorObservers: [observer],
              initialRoute: '/place',
              routes: {
                '/': (_) => const Text('home'),
                '/place': (_) => const Scaffold(body: _Place()),
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('step 0'));
      await tester.pump();
      await ready?.call();
      final opened = await owner.acquire(
        owner.grantFor(owner.topRoute!)!,
        PracticeAudioSide.output,
        assetId: clip,
      );
      ticket = opened.ticket!;
      final released = owner.release(ticket);
      await tester.pump(const Duration(milliseconds: 10));
      closing?.call();
      for (var i = 0; i < 10; i++) {
        await tester.pump(_ms20);
      }
      expect(await released, PracticeAudioReleaseStatus.blockedUnconfirmed);
      await shown(tester);
      expect(find.byKey(_recover), findsOneWidget);
      expect(find.text('step 1'), findsNothing);
    }

    testWidgets('a slow close gives the learner the same place back', (
      tester,
    ) async {
      final slow = _Slow();
      await endClip(tester, slow.lease);
      // "Back" under the page leaves no screen unseen.
      final place = owner.topRoute;
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      expect(owner.topRoute, same(place));
      slow.closing = false;
      await tester.pump(const Duration(milliseconds: 50));
      await shown(tester);
      expect(find.byKey(_recover), findsNothing);
      expect(find.text('step 1'), findsOneWidget);
      expect(owner.grantFor(owner.topRoute!), isNotNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('a close that fails after all keeps the page', (tester) async {
      final slow = _Slow();
      await endClip(tester, slow.lease);
      slow.port.requireExplicitRetryWithoutLeaseForTest();
      slow.closing = false;
      await tester.pump(const Duration(milliseconds: 50));
      await shown(tester);
      expect(find.byKey(_recover), findsOneWidget);
      expect(find.text('step 1', skipOffstage: false), findsNothing);
      await tester.tap(find.byKey(_recover));
      await tester.pumpAndSettle();
      expect(find.byKey(_recover), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    setUpAll(() async {
      await loadRealFonts();
      await prepareRootTranslations();
    });

    testWidgets('at the largest text the page scrolls to its button (O2-080)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 480);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = iosLargestText;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final slow = _Slow();
      await endClip(tester, slow.lease);
      final words = <String>{};
      for (final tag in ['en', 'tr', 'de', 'fr', 'pl']) {
        tester.platformDispatcher.localesTestValue = [Locale(tag)];
        await tester.pump();
        await shown(tester);
        final retry = find.byKey(_recover);
        expect(tester.takeException(), isNull, reason: tag);
        expect(largestTextFaults(tester), isEmpty, reason: tag);
        await tester.ensureVisible(retry);
        await tester.pump();
        final word = find.descendant(of: retry, matching: find.byType(Text));
        words.add(tester.widget<Text>(word).data!);
        expect(tester.getRect(retry).bottom, lessThanOrEqualTo(480));
        expect(retry.hitTestable(), findsOneWidget, reason: tag);
      }
      expect(words, hasLength(5), reason: 'each in its own language');
      slow.closing = false;
      await tester.pump(const Duration(milliseconds: 50));
      await shown(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    for (final (name, polls) in [('usual', 2), ('slow', 12)]) {
      testWidgets('a retry of a failed stop, $name: the app comes back once, '
          'after it', (tester) async {
        final native = _Native()..stopFails = true;
        await endClip(
          tester,
          native.lease,
          clip: 'ref-1',
          ready: () async {
            await (native.lease.port as NativeAudioArbiterChannel)
                .stageReference(Float32List(1), 44100);
          },
          closing: native.finish,
        );
        native.stopFails = false;
        await tester.tap(find.byKey(_recover));
        for (var i = 0; i < polls; i++) {
          await tester.pump(_ms20);
        }
        expect(find.byKey(_recover), findsOneWidget);
        expect(find.text('step 0', skipOffstage: false), findsNothing);
        native.finish();
        for (var i = 0; i < 5; i++) {
          await tester.pump(_ms20);
        }
        await shown(tester);
        expect(find.byKey(_recover), findsNothing);
        expect(find.text('step 0'), findsOneWidget);
        expect(owner.blocked, isFalse);
        expect(owner.grantFor(owner.topRoute!), isNotNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
    }

    testWidgets('a clip that is closing or still opening is waited for', (
      tester,
    ) async {
      final slow = _Slow()..closes = false;
      final user = ValueNotifier<String?>(null);
      final phase = ValueNotifier(MotionIdentityPhase.signedOut);
      addTearDown(user.dispose);
      addTearDown(phase.dispose);
      final audio = PracticeAudioRootOwner(
        userId: user,
        phase: phase,
        lease: slow.lease,
        allowAcquisition: true,
        initialLifecycleState: AppLifecycleState.resumed,
      );
      expect(await audio.audioClosed(), isTrue);
      final opened = slow.acquire();
      expect(slow.lease.phase, PracticeAudioLeasePhase.openingOutput);
      final asked = <bool>[];
      unawaited(audio.audioClosed().then(asked.add));
      slow.closes = true;
      final closed = opened.then((o) => slow.lease.release(o.ticket!));
      await tester.pump(_ms20);
      expect(slow.lease.phase, PracticeAudioLeasePhase.closingOutput);
      expect(asked, isEmpty);
      await tester.pump(const Duration(milliseconds: 40));
      expect(asked, isEmpty);
      slow.closing = false;
      await tester.pump(_ms20);
      await tester.pump(const Duration(milliseconds: 50));
      expect(await closed, PracticeAudioReleaseStatus.confirmedClosed);
      expect(asked, [true]);
      audio.dispose();
      await tester.pumpAndSettle();
    });

    testWidgets('a slow close ends quietly after the app is gone', (
      tester,
    ) async {
      final slow = _Slow();
      await endClip(tester, slow.lease);
      await tester.pumpWidget(const SizedBox());
      for (var i = 0; i < 20; i++) {
        await tester.pump(_ms20);
      }
      slow.closing = false; // the test ends without a pending timer
      await tester.pump(const Duration(milliseconds: 100));
      expect(slow.lease.phase, PracticeAudioLeasePhase.idle);
    });
  });
}
