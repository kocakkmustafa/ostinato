import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
// The deep-link check itself; Core does not export it.
// ignore: implementation_imports
import 'package:motion_account/src/motion_auth_callback.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

/// The address an e-mail link comes back to is written in four places: the
/// app, the two platform files and the pinned Core (its start check and the
/// allow list in its server settings). A link that fits only three of them
/// opens nothing, and a move of the Core pin can change the fourth. What the
/// live server allows is not read here.
Future<String> _addressOfTheApp() async {
  final root = Directory.systemTemp.createTempSync('auth_return_address');
  addTearDown(() => root.deleteSync(recursive: true));
  late final String address;
  Future<MotionAccountRuntime> fake({
    required String url,
    required String publishableKey,
    required MotionApp app,
    required String emailRedirectTo,
    required Future<void> Function(String userId) onDeletedAccount,
    required Future<Iterable<String>> Function() localAccountIds,
    MotionMembershipCache? membershipCache,
    LocalStorage? sessionStorage,
    MotionLastConfirmationStore? lastConfirmationStore,
  }) {
    address = emailRedirectTo;
    throw StateError('stop: runtime is not started in this test');
  }

  await expectLater(
    startMotionRuntime(
      supportRoot: root,
      onDeletedAccount: (_) async {},
      localAccountIds: () async => const <String>[],
      membershipCache: MotionMembershipCache(),
      initialize: fake,
    ),
    throwsStateError,
  );
  return address;
}

/// The Core checkout this build uses, and the commit pubspec.yaml pins.
({Directory root, String pin}) _core() {
  final block = RegExp(
    r'^  motion_account:\n(?:    .*\n)+',
    multiLine: true,
  ).firstMatch(File('pubspec.yaml').readAsStringSync())![0]!;
  final pin = RegExp(r'ref: ([0-9a-f]{40})').firstMatch(block)![1]!;
  final config = File('.dart_tool/package_config.json');
  final json = jsonDecode(config.readAsStringSync()) as Map<String, dynamic>;
  final account = (json['packages'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .singleWhere((p) => p['name'] == 'motion_account');
  // <checkout>/packages/motion_account
  final package = Directory.fromUri(
    config.absolute.uri.resolve(account['rootUri'] as String),
  );
  return (root: package.parent.parent, pin: pin);
}

void main() {
  test('the pinned Core knows the return address', () async {
    final address = await _addressOfTheApp();
    final core = _core();
    expect(core.root.path, contains(core.pin), reason: 'not the pinned Core');

    final settings = File('${core.root.path}/supabase/config.toml');
    final allowed = RegExp(
      r'^additional_redirect_urls = \[([^\]]*)\]',
      multiLine: true,
    ).firstMatch(settings.readAsStringSync())![1]!;
    expect(
      RegExp('"([^"]*)"').allMatches(allowed).map((m) => m[1]),
      contains(address),
    );

    // Core does not start with an address it does not know.
    Future<void> start(String redirect) => MotionAccountRuntime.initialize(
      url: 'https://motion.example.invalid',
      publishableKey: 'public-test-key',
      app: MotionApp.ostinato,
      emailRedirectTo: redirect,
      onDeletedAccount: (_) async {},
      localAccountIds: () async => const <String>[],
    );
    await expectLater(start('${address}s'), throwsArgumentError);

    // And takes a link to this address only.
    final redirect = Uri.parse(address);
    expect(
      isMotionAuthCallback(Uri.parse('$address?code=a'), redirect),
      isTrue,
    );
    expect(
      isMotionAuthCallback(Uri.parse('${address}s?code=a'), redirect),
      isFalse,
    );
    expect(address, 'com.yulalab.${MotionApp.ostinato.name}://auth/callback');
  });

  test('both platforms open the app for the return address', () async {
    final address = Uri.parse(await _addressOfTheApp());

    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final filters = [
      for (final m in RegExp(
        r'<intent-filter[^>]*>(.*?)</intent-filter>',
        dotAll: true,
      ).allMatches(manifest))
        if (m[1]!.contains('android:scheme="${address.scheme}"')) m[1]!,
    ];
    expect(filters, hasLength(1));
    for (final part in [
      'android.intent.action.VIEW',
      'android.intent.category.DEFAULT',
      'android.intent.category.BROWSABLE',
      'android:host="${address.host}"',
      'android:path="${address.path}"',
    ]) {
      expect(filters.single, contains(part));
    }

    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final schemes = RegExp(
      r'<key>CFBundleURLSchemes</key>\s*<array>(.*?)</array>',
      dotAll: true,
    ).firstMatch(plist)![1]!;
    expect(schemes, contains('<string>${address.scheme}</string>'));
  });
}
