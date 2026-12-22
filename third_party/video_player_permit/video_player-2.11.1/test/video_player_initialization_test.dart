// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'video_player_test.dart' show FakeVideoPlayerPlatform, testPermit;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeVideoPlayerPlatform fakeVideoPlayerPlatform;

  setUp(() {
    VideoPlayerPlatform.instance = fakeVideoPlayerPlatform =
        FakeVideoPlayerPlatform();
  });

  test('no global plugin init before the permitted create', () async {
    final controller = VideoPlayerController.networkUrl(
      Uri.parse('https://127.0.0.1'),
    );
    await controller.initializeWithPermit(testPermit);
    expect(fakeVideoPlayerPlatform.calls.first, 'createWithOptions');
    expect(fakeVideoPlayerPlatform.calls, isNot(contains('init')));
  });

  test('web configuration is applied (web only)', () async {
    const expected = VideoPlayerWebOptions(
      allowContextMenu: false,
      allowRemotePlayback: false,
      controls: VideoPlayerWebOptionsControls.enabled(),
    );

    final controller = VideoPlayerController.networkUrl(
      Uri.parse('https://127.0.0.1'),
      videoPlayerOptions: VideoPlayerOptions(webOptions: expected),
    );
    await controller.initializeWithPermit(testPermit);

    expect(
      () {
        fakeVideoPlayerPlatform.calls.singleWhere(
          (String call) => call == 'setWebOptions',
        );
      },
      returnsNormally,
      reason: 'setWebOptions must be called exactly once.',
    );
    expect(
      fakeVideoPlayerPlatform.webOptions[controller.playerId],
      expected,
      reason: 'web options must be passed to the platform',
    );
  }, skip: !kIsWeb);

  test('video view type is applied', () async {
    const VideoViewType expected = VideoViewType.platformView;

    final controller = VideoPlayerController.networkUrl(
      Uri.parse('https://127.0.0.1'),
      viewType: expected,
    );
    await controller.initializeWithPermit(testPermit);

    expect(
      () {
        fakeVideoPlayerPlatform.calls.singleWhere(
          (String call) => call == 'createWithOptions',
        );
      },
      returnsNormally,
      reason: 'createWithOptions must be called exactly once.',
    );
    expect(
      fakeVideoPlayerPlatform.viewTypes[controller.playerId],
      expected,
      reason: 'view type must be passed to the platform',
    );
  });

  group('native video permit', () {
    final uri = Uri.parse('https://127.0.0.1');

    test('initialize() is refused and reaches no platform', () async {
      final controller = VideoPlayerController.networkUrl(uri);

      await expectLater(controller.initialize(), throwsStateError);

      expect(fakeVideoPlayerPlatform.calls, isEmpty);
    });

    test('the exact permit reaches the create call', () async {
      final controller = VideoPlayerController.networkUrl(uri);
      addTearDown(controller.dispose);

      await controller.initializeWithPermit(testPermit);

      expect(
        fakeVideoPlayerPlatform.creationOptions.single.permit,
        same(testPermit),
      );
    });

    test('an open controller does not create a second player', () async {
      final controller = VideoPlayerController.networkUrl(uri);
      addTearDown(controller.dispose);
      await controller.initializeWithPermit(testPermit);

      await expectLater(
        controller.initializeWithPermit(testPermit),
        throwsStateError,
      );

      expect(fakeVideoPlayerPlatform.creationOptions, hasLength(1));
    });

    test('a disposed controller does not create a player', () async {
      final controller = VideoPlayerController.networkUrl(uri);
      await controller.dispose();

      await expectLater(
        controller.initializeWithPermit(testPermit),
        throwsStateError,
      );

      expect(fakeVideoPlayerPlatform.calls, isEmpty);
    });

    test('dispose during create releases the player that arrives', () async {
      final platform = _GatedPlatform();
      VideoPlayerPlatform.instance = platform;
      final controller = VideoPlayerController.networkUrl(uri);
      final Future<void> opened = expectLater(
        controller.initializeWithPermit(testPermit),
        throwsStateError,
      );
      await platform.entered.future;

      final Future<void> disposed = controller.dispose();
      expect(platform.disposedPlayers, isEmpty);
      platform.playerId.complete(42);
      await opened;
      await disposed;

      expect(platform.disposedPlayers, <int>[42]);
    });

    test('a create without a player ID fails and disposes nothing', () async {
      final platform = _GatedPlatform()..playerId.complete(null);
      VideoPlayerPlatform.instance = platform;
      final controller = VideoPlayerController.networkUrl(uri);

      await expectLater(
        controller.initializeWithPermit(testPermit),
        throwsStateError,
      );
      expect(controller.value.hasError, isTrue);
      await controller.dispose();

      expect(platform.disposedPlayers, isEmpty);
    });

    test('an open player stays with the platform that created it', () async {
      final controller = VideoPlayerController.networkUrl(uri);
      await controller.initializeWithPermit(testPermit);
      final other = FakeVideoPlayerPlatform();
      VideoPlayerPlatform.instance = other;

      await controller.setVolume(.5);
      await controller.dispose();

      expect(
        fakeVideoPlayerPlatform.calls,
        containsAllInOrder(<String>['setVolume', 'dispose']),
      );
      expect(other.calls, isEmpty);
    });

    testWidgets('the view comes from the platform that created the player', (
      WidgetTester tester,
    ) async {
      final controller = VideoPlayerController.networkUrl(uri);
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.initializeWithPermit(testPermit));
      VideoPlayerPlatform.instance = _GatedPlatform();

      await tester.pumpWidget(VideoPlayer(controller));

      expect(find.byType(Texture), findsOneWidget);
      expect(find.byType(Placeholder), findsNothing);
    });
  });
}

/// Holds the native create open until the test answers it.
class _GatedPlatform extends FakeVideoPlayerPlatform {
  final Completer<void> entered = Completer<void>();
  final Completer<int?> playerId = Completer<int?>();
  final List<int> disposedPlayers = <int>[];

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) {
    entered.complete();
    return playerId.future;
  }

  @override
  Future<void> dispose(int playerId) async => disposedPlayers.add(playerId);

  @override
  Widget buildView(int playerId) => const Placeholder();
}
