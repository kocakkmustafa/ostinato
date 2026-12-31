import 'package:motion_account/motion_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthResponse, User, UserResponse;

import 'account_ownership_epoch.dart';
import 'account_removal/account_removal.dart';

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
    AccountRemoval? removal,
    Future<SignOutChoice?> Function()? askSignOut,
    void Function()? onRecentSignInNeeded,
    void Function()? onAgeStated,
    bool limitUndeclaredAge = false,
  }) : _delegate = delegate,
       _limitUndeclaredAge = limitUndeclaredAge,
       _removal = removal,
       _askSignOut = askSignOut,
       _onRecentSignInNeeded = onRecentSignInNeeded,
       _onAgeStated = onAgeStated,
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
  /// answer on this device. Null while the parent path is closed and
  /// no such answer is kept.
  final Future<bool> Function(MotionAgeDeclaration age)? _signUpClosed;

  /// Opens the parent page instead of the refused sign-up.
  final void Function()? _onSignUpClosed;

  /// O2-060. Without these two a sign-out keeps the data and asks nothing.
  final AccountRemoval? _removal;
  final Future<SignOutChoice?> Function()? _askSignOut;

  /// Tells the person why the password was not changed.
  final void Function()? _onRecentSignInNeeded;

  /// O2-059: a purchase can wait for the age that was just stated.
  final void Function()? _onAgeStated;

  /// O2-057: an account without a stated age cannot write the shared profile.
  final bool _limitUndeclaredAge;

  /// The page can be older than the answer, so the age is read right before the
  /// write; one that cannot be read is no answer. The name belongs to the
  /// account that was signed in when it was saved, not to one that came after.
  @override
  Future<void> saveDisplayName(String name) async {
    if (_limitUndeclaredAge) {
      final owner = currentUser?.id;
      final age = await ageStatus();
      if (!age.declared || currentUser?.id != owner) {
        throw StateError('No stated age for this account');
      }
    }
    return super.saveDisplayName(name);
  }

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
    final band = await super.recordAgeDeclaration(age);
    _onAgeStated?.call();
    return band;
  }

  /// The person decides what happens to their data on this phone. No answer,
  /// or another account by then: nothing happens.
  @override
  Future<void> signOut() async {
    final id = _delegate.currentUser?.id;
    final removal = _removal;
    final ask = _askSignOut;
    if (id == null || removal == null) return _delegate.signOut();
    if (ask == null) return removal.signOutAndKeep(_delegate);
    final choice = await ask();
    if (choice == null || _delegate.currentUser?.id != id) return;
    if (choice == SignOutChoice.keepData) {
      return removal.signOutAndKeep(_delegate);
    }
    // Core drops the session on this phone before it asks the server, so after
    // that a signed-in person has signed in again.
    User? leaving;
    await removal.signOutAndRemove(
      accountUserId: id,
      signOut: () async {
        // Moving the data aside can take a moment. Whoever is signed in by
        // then keeps their session.
        final user = _delegate.currentUser;
        if (user?.id != id) return;
        leaving = user;
        await _delegate.signOut();
      },
      sameSession: () =>
          leaving == null || identical(leaving, _delegate.currentUser),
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
