import 'package:motion_account/motion_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthResponse, UserResponse;

import 'account_ownership_epoch.dart';
import 'account_removal/account_removal.dart';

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
    AccountRemoval? removal,
    Future<SignOutChoice?> Function()? askSignOut,
    void Function()? onRecentSignInNeeded,
  }) : _delegate = delegate,
       _removal = removal,
       _askSignOut = askSignOut,
       _onRecentSignInNeeded = onRecentSignInNeeded,
       _signUpClosed = signUpClosed,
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

  /// O2-060. Without these two a sign-out keeps the data and asks nothing.
  final AccountRemoval? _removal;
  final Future<SignOutChoice?> Function()? _askSignOut;

  /// Tells the person why the password was not changed.
  final void Function()? _onRecentSignInNeeded;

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

  /// The person decides what happens to their data on this phone. No answer,
  /// or another account by then: nothing happens.
  @override
  Future<void> signOut() async {
    final id = _delegate.currentUser?.id;
    final removal = _removal;
    final ask = _askSignOut;
    if (id == null || removal == null || ask == null) {
      return _delegate.signOut();
    }
    final choice = await ask();
    bool signedIn() => _delegate.currentUser?.id == id;
    if (choice == null || !signedIn()) return;
    if (choice == SignOutChoice.keepData) return _delegate.signOut();
    await removal.signOutAndRemove(
      accountUserId: id,
      signOut: _delegate.signOut,
      signedIn: signedIn,
    );
  }

  /// OST-093: the server can ask for a recent sign-in before it changes a
  /// password. The shared page has no words for that refusal.
  @override
  Future<UserResponse> updatePassword(String password) async {
    try {
      return await _delegate.updatePassword(password);
    } on AuthException catch (error) {
      if (error.code == 'reauthentication_needed') {
        _onRecentSignInNeeded?.call();
      }
      rethrow;
    }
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
