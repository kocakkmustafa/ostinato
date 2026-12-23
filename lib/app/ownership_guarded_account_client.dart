import 'package:motion_account/motion_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthResponse;

import 'account_ownership_epoch.dart';

/// No other age is taken on this device: under 13 was the answer here before.
final class AgeSignUpClosed implements Exception {
  const AgeSignUpClosed();
}

/// The page owns this wrapper before its dialog opens. All remote account
/// behavior remains in the shared client, including the strict UUID receipt.
final class OwnershipGuardedAccountClient extends MotionAccountClient {
  OwnershipGuardedAccountClient({
    required MotionAccountClient delegate,
    required AccountOwnershipEpoch ownership,
    required AccountPageOwnership pageOwnership,
    Future<bool> Function()? signUpClosed,
    void Function({required bool localFilesPending})? onDeleted,
  }) : _delegate = delegate,
       _signUpClosed = signUpClosed,
       _onDeleted = onDeleted,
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

  /// O2-096: the server confirmed this deletion; the page is gone by then.
  final void Function({required bool localFilesPending})? _onDeleted;

  /// O2-044: true while a parent has not approved, or refused. Null while the
  /// parent path is switched off.
  final Future<bool> Function()? _signUpClosed;

  /// Entering another age does not reopen sign-up. Asked again for every
  /// attempt: the page can be older than the answer.
  @override
  Future<AuthResponse> signUpWithAge({
    required String email,
    required String password,
    required MotionAgeDeclaration age,
  }) async {
    if (await _signUpClosed?.call() ?? false) throw const AgeSignUpClosed();
    return super.signUpWithAge(email: email, password: password, age: age);
  }

  /// The same for a signed-in account that has no birth month yet.
  @override
  Future<MotionAgeBand> recordAgeDeclaration(MotionAgeDeclaration age) async {
    if (await _signUpClosed?.call() ?? false) throw const AgeSignUpClosed();
    return super.recordAgeDeclaration(age);
  }

  @override
  Future<void> deleteCommonAccount({
    Future<void> Function(String userId)? afterRemoteDelete,
  }) async {
    // Capture page lifetime and request token before the shared client yields.
    final action = _ownership.beginDeletion(_pageOwnership);
    try {
      await _delegate.deleteCommonAccount(
        afterRemoteDelete: (confirmedId) => _ownership.retireConfirmed(
          action,
          confirmedId,
          filesOnlyCleanup: afterRemoteDelete,
        ),
      );
    } on MotionLocalCleanupPending {
      _onDeleted?.call(localFilesPending: true);
      rethrow;
    }
    _onDeleted?.call(localFilesPending: false);
  }
}
