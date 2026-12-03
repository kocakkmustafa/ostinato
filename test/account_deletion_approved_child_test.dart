import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:ostinato/app/parental_consent/parental_consent_controller.dart';

// OST-044 (C), H-28 add-on 2 (B-i), characterization: an approved child whose
// account is deleted leaves no marker and no token (the token is consumed at
// sign-up). A new registration on the same device then starts from the parent
// approval flow again, never straight to an account. No network, no secure
// storage; the gateway is a fake.
const _user = '3f2b8a54-0c1d-4e7a-9b66-2d5c1f0a7e11';

class _Gateway implements ParentalConsentGateway {
  MotionDeviceConsentStatus current = const MotionDeviceConsentStatus(
    state: MotionParentalConsent.approved,
  );
  final calls = <String>[];

  @override
  Future<MotionDeviceConsentStatus> request({
    required String deviceToken,
    required String parentEmail,
    required String locale,
  }) async {
    calls.add('request');
    return const MotionDeviceConsentStatus(
      state: MotionParentalConsent.pending,
    );
  }

  @override
  Future<MotionDeviceConsentStatus> status(String deviceToken) async {
    calls.add('status');
    return current;
  }

  @override
  Future<void> signUpUnderThirteen({
    required String email,
    required String password,
    required MotionAgeDeclaration age,
    required String deviceToken,
  }) async {
    calls.add('signUp');
  }
}

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('ostinato_ost044b_'));
  tearDown(() => root.deleteSync(recursive: true));

  ParentalConsentController controller(_Gateway gw) =>
      ParentalConsentController(
        gateway: gw,
        tokenStore: ConsentTokenStore(directory: root),
        markBlocked: () => AgeGateStore(directory: root).markBlocked(),
        locale: 'en',
      );

  test(
    'approved child deletes the account: no marker, no token, next sign-up asks a parent again',
    () async {
      final gw = _Gateway();
      final first = controller(gw);
      addTearDown(first.dispose);
      await first.load();
      expect(first.phase, ConsentPhase.approved);
      final created = await first.createAccount(
        email: 'child@example.com',
        password: 'pw-pw-pw-1',
        age: const MotionAgeDeclaration(
          birthYear: 2018,
          birthMonth: 5,
          countryCode: 'TR',
          policyVersion: MotionAgePolicy.version,
        ),
      );
      expect(created, isTrue);
      // The controller drops the token after sign-up, but a failed drop leaves
      // the file (see createAccount). Recreate that leftover so the deletion's
      // root cleanup is observable: without it this test cannot tell whether
      // the cleanup ran at all.
      await ConsentTokenStore(directory: root).readOrCreate();
      expect(
        File(
          '${root.path}/ostinato.parental_consent_token.v1.json',
        ).existsSync(),
        isTrue,
      );

      Directory('${root.path}/accounts/$_user').createSync(recursive: true);
      File(
        '${root.path}/accounts/$_user/sessions.jsonl',
      ).writeAsStringSync('{}\n');
      await deleteAccountData(root, _user);

      expect(
        File(
          '${root.path}/ostinato.parental_consent_token.v1.json',
        ).existsSync(),
        isFalse,
      );
      expect(
        File('${root.path}/ostinato.age_gate.v1.json').existsSync(),
        isFalse,
      );
      expect(await AgeGateStore(directory: root).read(), isFalse);

      // New registration on the same device: the server answers "none" for the
      // fresh token, so the flow asks for a parent e-mail; no account is offered.
      gw.current = const MotionDeviceConsentStatus(
        state: MotionParentalConsent.none,
      );
      final second = controller(gw);
      addTearDown(second.dispose);
      await second.load();
      expect(second.phase, ConsentPhase.needParentEmail);
      expect(
        await second.createAccount(
          email: 'again@example.com',
          password: 'pw-pw-pw-1',
          age: const MotionAgeDeclaration(
            birthYear: 2018,
            birthMonth: 5,
            countryCode: 'TR',
            policyVersion: MotionAgePolicy.version,
          ),
        ),
        isFalse,
      );
      expect(
        gw.calls.where((e) => e == 'signUp').length,
        1,
        reason: 'only the first sign-up',
      );
    },
  );
}
