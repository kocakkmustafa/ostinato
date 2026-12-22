import 'dart:async';

import 'package:flutter/material.dart';

import 'account_connection.dart';

/// Placed around the signed-in shell's first page (O2-057): an account that
/// never stated its age is asked once per start. It waits until the first page
/// is in front, so it never covers a lesson or a purchase. Offline, unknown or
/// switched off: nothing is shown.
class AgeQuestionHost extends StatefulWidget {
  const AgeQuestionHost({
    super.key,
    required this.connection,
    required this.userId,
    required this.child,
  });

  final AccountConnection? connection;
  final String? userId;
  final Widget child;

  @override
  State<AgeQuestionHost> createState() => _AgeQuestionHostState();
}

class _AgeQuestionHostState extends State<AgeQuestionHost> {
  Animation<double>? _cover;
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cover = ModalRoute.of(context)?.secondaryAnimation;
    if (identical(cover, _cover)) return;
    _cover?.removeStatusListener(_uncovered);
    _cover = cover?..addStatusListener(_uncovered);
  }

  @override
  void dispose() {
    _cover?.removeStatusListener(_uncovered);
    super.dispose();
  }

  Future<void> _look() async {
    final question = widget.connection?.ageQuestion;
    final userId = widget.userId;
    if (question == null || userId == null || question.askedUserId == userId) {
      return;
    }
    try {
      _missing = await question.missing();
    } on Object {
      return;
    }
    _ask();
  }

  void _uncovered(AnimationStatus status) {
    if (status.isDismissed) _ask();
  }

  void _ask() {
    if (!_missing || !mounted) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => unawaited(_open()))
      ..ensureVisualUpdate();
  }

  Future<void> _open() async {
    if (!_missing ||
        !mounted ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    // A purchase that goes on after sign-in asks for the age itself.
    if (widget.connection?.membershipResume?.pending != null) return;
    final question = widget.connection!.ageQuestion!;
    _missing = false;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: question.pageBuilder));
    // Only when it was closed: a shell that was replaced meanwhile asks again.
    question.askedUserId = widget.userId;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
