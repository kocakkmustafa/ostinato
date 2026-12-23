import 'dart:async';

import 'package:flutter/material.dart';

import 'account_connection.dart';

/// Placed around a first page of the signed-in shell (O2-057): an account that
/// never stated its age is asked once per start. It waits until that page is
/// in front and [idle], so it never covers a lesson, a dialog or a purchase.
/// Offline, unknown or switched off: nothing is shown.
class AgeQuestionHost extends StatefulWidget {
  const AgeQuestionHost({super.key, this.idle = true, required this.child});

  /// False while a practice runs inside [child].
  final bool idle;
  final Widget child;

  @override
  State<AgeQuestionHost> createState() => _AgeQuestionHostState();
}

class _AgeQuestionHostState extends State<AgeQuestionHost> {
  bool _looking = false;
  bool _done = false;

  /// Runs again when another page or a dialog above has closed: the route
  /// tells its dependents that it is current.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AccountScope.maybeOf(context);
    ModalRoute.isCurrentOf(context);
    _askSoon();
  }

  @override
  void didUpdateWidget(AgeQuestionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.idle && !oldWidget.idle) _askSoon();
  }

  void _askSoon() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => unawaited(_ask()))
    ..ensureVisualUpdate();

  /// The account to ask, or null while it is not the moment.
  String? _ready() {
    if (!mounted || !widget.idle) return null;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return null;
    final scope = AccountScope.maybeOf(context);
    final connection = scope?.connection;
    final userId = scope?.currentUserId;
    // A purchase that goes on after sign-in asks for the age itself.
    if (connection?.ageQuestion == null ||
        connection!.ageQuestion!.askedUserId == userId ||
        connection.membershipResume?.pending != null) {
      return null;
    }
    return userId;
  }

  Future<void> _ask() async {
    final userId = _ready();
    if (_done || _looking || userId == null) return;
    final question = AccountScope.maybeOf(context)!.connection!.ageQuestion!;
    _looking = true;
    try {
      // Read right before it opens: an age can be stated on another page.
      final missing = await question.missing();
      if (!missing) {
        _done = true;
        return;
      }
      if (!mounted || _ready() != userId) return;
      _done = true;
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute<void>(builder: question.pageBuilder));
      // Only when it was closed: a shell that was replaced meanwhile asks again.
      question.askedUserId = userId;
    } on Object {
      return; // Unknown: the next time this page is in front.
    } finally {
      _looking = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
