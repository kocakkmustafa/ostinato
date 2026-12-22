import 'package:flutter/foundation.dart';
import 'package:ostinato/app/sync/progress_sync.dart';

/// A sync that only shows a [status] and writes down what the screen asks of
/// it ([calls]). What the real one does: `o2_088_progress_sync_test.dart`.
final class ShownProgressSync extends ChangeNotifier implements ProgressSync {
  ShownProgressSync([this._status = const ProgressSyncStatus()]);

  ProgressSyncStatus _status;
  final List<String> calls = [];

  /// What an answer does: fails, or takes its time.
  Future<void> Function()? answer;

  @override
  ProgressSyncStatus get status => _status;
  set status(ProgressSyncStatus status) {
    _status = status;
    notifyListeners();
  }

  @override
  Future<bool> isOnFor(String accountUserId) async => _status.on;

  Future<void> _call(String name) async {
    calls.add(name);
    await answer?.call();
  }

  @override
  Future<void> sync({bool asked = false}) =>
      asked ? _call('sync asked') : _call('sync');
  @override
  Future<void> setOn(bool on) => _call('on $on');
  @override
  Future<void> answerReset({required bool inAccount}) =>
      _call('reset inAccount $inAccount');
  @override
  Future<void> answerOlder({
    required bool keep,
    required Set<String> lessons,
  }) => _call('older keep $keep ${lessons.join(' ')}');
  @override
  Future<void> answerGuest({required bool add}) => _call('guest add $add');
  @override
  Future<void> dismissNotes() => _call('dismiss');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Everything the card can say at once, for layout and language checks.
final fullProgressSyncStatus = ProgressSyncStatus(
  phase: ProgressSyncPhase.signInAgain,
  on: true,
  lastSuccessAt: DateTime.utc(2026, 12, 22, 9),
  pending: 12,
  olderLessons: const {'a', 'b', 'c'},
  resetQuestion: true,
  deletionPending: true,
  guestOffer: true,
  joined: 4,
  deletedElsewhere: 5,
  refused: 6,
  newerRecords: 7,
);
