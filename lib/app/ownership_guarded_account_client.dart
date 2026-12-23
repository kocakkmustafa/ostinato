import 'package:motion_account/motion_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthResponse;

import 'account_ownership_epoch.dart';

/// No other age is taken on this device: under 13 was the answer here before.
final class AgeSignUpClosed implements MotionAgeAnswerRefused {
  const AgeSignUpClosed();
}

/// The page owns this wrapper before its dialog opens. All remote account
/// behavior remains in the shared client, including the strict UUID receipt.
final class OwnershipGuardedAccountClient extends MotionAccountClient {
  OwnershipGuardedAccountClient({
    required MotionAccountClient delegate,
    required AccountOwnershipEpoch ownership,
    required AccountPageOwnership pageOwnership,
    Future<bool> Function(MotionAgeDeclaration age)? signUpClosed,
    void Function()? onSignUpClosed,
  }) : _delegate = delegate,
       _signUpClosed = signUpClosed,
       _onSignUpClosed = onSignUpClosed,
       _ownership = ownership,
       _pageOwnership = pageOwnership,
       super(
         supabase: delegate.supabase,
         app: delegate.app,
         emailRedirectTo: delegate.emailRedirectTo,
       );

  final MotionAccountClient _delegate;
  final AccountOwnershipEpoch _ownership;
  final AccountPageOwnership _pageOwnership;

  /// O2-044: whether this age is not taken here, because under 13 was the
  /// answer on this device. Null while the parent path is switched off.
  final Future<bool> Function(MotionAgeDeclaration age)? _signUpClosed;

  /// Opens the parent page instead of the refused sign-up.
  final void Function()? _onSignUpClosed;

  /// Entering another age does not reopen sign-up. Asked again for every
  /// attempt: the page can be older than the answer.
  @override
  Future<AuthResponse> signUpWithAge({
    required String email,
    required String password,
    required MotionAgeDeclaration age,
  }) async {
    if (await _signUpClosed?.call(age) ?? false) {
      _onSignUpClosed?.call();
      throw const AgeSignUpClosed();
    }
    return super.signUpWithAge(email: email, password: password, age: age);
  }

  /// The same for a signed-in account that has no birth month yet. It stays
  /// limited; the parent page would lead it to a second account (O2-057).
  @override
  Future<MotionAgeBand> recordAgeDeclaration(MotionAgeDeclaration age) async {
    if (await _signUpClosed?.call(age) ?? false) throw const AgeSignUpClosed();
    return super.recordAgeDeclaration(age);
  }

  @override
  Future<void> deleteCommonAccount({
    Future<void> Function(String userId)? afterRemoteDelete,
  }) async {
    // Capture page lifetime and request token before the shared client yields.
    final action = _ownership.beginDeletion(_pageOwnership);
    await _delegate.deleteCommonAccount(
      afterRemoteDelete: (confirmedId) => _ownership.retireConfirmed(
        action,
        confirmedId,
        filesOnlyCleanup: afterRemoteDelete,
      ),
    );
  }
}
