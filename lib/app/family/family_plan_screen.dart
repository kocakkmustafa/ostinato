import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:motion_account/motion_account.dart';

import '../design/busy.dart';
import '../design/ostinato_tokens.dart';
import '../ui_copy.dart';
import 'cancel_help_screen.dart';
import 'family_plan.dart';
import 'family_plan_copy.dart';

/// What the screen hands back to the page that opened it.
enum FamilyPlanExit { restore }

/// Invite, join, remove, leave and restore for one account (OS-52). Every
/// state shown is the server's last answer; nothing is kept on the phone.
class FamilyPlanScreen extends StatefulWidget {
  const FamilyPlanScreen({
    super.key,
    required this.client,
    required this.currentUserId,
    this.accountPageBuilder,
  });

  final FamilyPlanClient client;

  /// Asked after every answer: another account's answer is never shown.
  final String? Function() currentUserId;
  final WidgetBuilder? accountPageBuilder;

  @override
  State<FamilyPlanScreen> createState() => _FamilyPlanScreenState();
}

class _FamilyPlanScreenState extends State<FamilyPlanScreen> {
  FamilyStatus? _status;
  FamilyInvite? _invite;
  UiCopy? _notice;
  bool _busy = true;
  final _label = TextEditingController();
  final _code = TextEditingController();

  bool get _same => widget.currentUserId() == widget.client.userId;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _label.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    final answer = await widget.client.status();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _take(answer);
    });
  }

  /// One change. Whatever goes wrong, the state is asked again and shown;
  /// the change itself is never sent a second time.
  Future<void> _change(Future<FamilyAnswer> Function() send) async {
    if (_busy || !_same) return;
    setState(() {
      _busy = true;
      _notice = null;
      _invite = null;
    });
    var answer = await send();
    if (!mounted) return;
    final error = answer.error;
    final invite = answer.invite;
    if (_same &&
        error != FamilyError.off &&
        error != FamilyError.unauthorized &&
        error != FamilyError.accountChanged &&
        (error != null || answer.status == null)) {
      answer = await widget.client.status();
      if (!mounted) return;
    }
    setState(() {
      _busy = false;
      _take(answer);
      if (!_same) return;
      _invite = invite;
      if (error != null) {
        _notice = error == FamilyError.unavailable
            ? FamilyPlanCopy.unsure
            : _errorCopy(error);
      } else {
        _label.clear();
        _code.clear();
      }
    });
  }

  /// Inside setState.
  void _take(FamilyAnswer answer) {
    final error = answer.error;
    if (!_same || error == FamilyError.accountChanged) {
      _status = null;
      _invite = null;
      _notice = FamilyPlanCopy.accountChanged;
    } else if (error == FamilyError.off || error == FamilyError.unauthorized) {
      _status = null;
      _notice = _errorCopy(error!);
    } else if (error != null) {
      // What was on the page may be old now: show nothing rather than that.
      _status = null;
      _notice = error == FamilyError.unavailable
          ? FamilyPlanCopy.loadFailed
          : _errorCopy(error);
    } else {
      _status = answer.status;
    }
  }

  static UiCopy _errorCopy(FamilyError error) => switch (error) {
    FamilyError.unauthorized => FamilyPlanCopy.signInAgain,
    FamilyError.off => FamilyPlanCopy.off,
    FamilyError.unavailable => FamilyPlanCopy.loadFailed,
    FamilyError.rateLimited => FamilyPlanCopy.rateLimited,
    FamilyError.accountChanged => FamilyPlanCopy.accountChanged,
    FamilyError.ageRequired => FamilyPlanCopy.ageRequired,
    FamilyError.restricted => FamilyPlanCopy.restricted,
    FamilyError.noPlan => FamilyPlanCopy.noPlanToInvite,
    FamilyError.placesFull => FamilyPlanCopy.placesFull,
    FamilyError.alreadyMember => FamilyPlanCopy.alreadyMember,
    FamilyError.ownerCannotJoin => FamilyPlanCopy.ownerCannotJoin,
    FamilyError.inviteNotFound => FamilyPlanCopy.inviteNotFound,
    FamilyError.planInactive => FamilyPlanCopy.planInactive,
    FamilyError.storeUnavailable => FamilyPlanCopy.storeUnavailable,
  };

  Future<bool> _confirm(UiCopy question, UiCopy yes) async {
    final no = MotionAccountLocalizations.of(
      context,
    ).text(MotionAccountString.cancel);
    final answer = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        content: Text(uiText(dialog, question)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(no),
          ),
          FilledButton(
            key: const Key('family-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(uiText(dialog, yes)),
          ),
        ],
      ),
    );
    return answer == true && mounted;
  }

  Future<void> _remove(FamilySeat seat) async {
    final asked = await _confirm(
      seat.joined ? FamilyPlanCopy.removeAsk : FamilyPlanCopy.cancelInviteAsk,
      seat.joined ? FamilyPlanCopy.remove : FamilyPlanCopy.cancelInvite,
    );
    if (asked) await _change(() => widget.client.remove(seat.id));
  }

  Future<void> _leave() async {
    if (await _confirm(FamilyPlanCopy.leaveAsk, FamilyPlanCopy.leave)) {
      await _change(widget.client.leave);
    }
  }

  Future<void> _copy(String code) async {
    final copied = uiText(context, FamilyPlanCopy.codeCopied);
    final messenger = ScaffoldMessenger.maybeOf(context);
    await Clipboard.setData(ClipboardData(text: code));
    messenger?.showSnackBar(SnackBar(content: Text(copied)));
  }

  Future<void> _openAccount() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: widget.accountPageBuilder!));
    if (mounted) await _load();
  }

  String _date(DateTime at) =>
      MaterialLocalizations.of(context).formatMediumDate(at.toLocal());

  Widget _text(UiCopy copy, {Map<String, Object?> values = const {}}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
        child: Text(uiText(context, copy, values: values)),
      );

  Widget _heading(UiCopy copy) => Padding(
    padding: const EdgeInsets.only(
      top: OstinatoSpace.md,
      bottom: OstinatoSpace.sm,
    ),
    child: Semantics(
      header: true,
      child: Text(
        uiText(context, copy),
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ),
  );

  List<Widget> _seat(int number, FamilySeat seat) {
    final label = seat.label;
    final since = seat.joined ? seat.joinedAt : seat.inviteExpiresAt;
    return [
      const Divider(),
      label == null
          ? _text(FamilyPlanCopy.place, values: {'v0': number})
          : Padding(
              padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
              child: Text(label),
            ),
      if (since != null)
        _text(
          seat.joined ? FamilyPlanCopy.joinedOn : FamilyPlanCopy.invitedUntil,
          values: {'v0': _date(since)},
        ),
      OutlinedButton(
        key: Key('family-remove-${seat.id}'),
        onPressed: _busy ? null : () => _remove(seat),
        child: Text(
          uiText(
            context,
            seat.joined ? FamilyPlanCopy.remove : FamilyPlanCopy.cancelInvite,
          ),
        ),
      ),
    ];
  }

  List<Widget> _body(FamilyStatus status) {
    final plan = status.plan;
    final membership = status.membership;
    final allowed = status.join == FamilyJoin.allowed;
    // A person holds one place; an owner with an active plan takes none.
    final mayJoin = membership == null && plan?.active != true;
    return [
      if (plan == null && membership == null) _text(FamilyPlanCopy.noPlan),
      if (membership != null) ...[
        _text(switch (membership.active) {
          true => FamilyPlanCopy.memberActive,
          false => FamilyPlanCopy.memberInactive,
          null => FamilyPlanCopy.memberUnknown,
        }),
        if (status.ownSubscription) _text(FamilyPlanCopy.ownSubscription),
        OutlinedButton(
          key: const Key('family-leave'),
          onPressed: _busy ? null : _leave,
          child: Text(uiText(context, FamilyPlanCopy.leave)),
        ),
      ],
      if (plan != null) ...[
        _heading(FamilyPlanCopy.yourPlan),
        if (plan.active == true && plan.validUntil != null)
          _text(
            FamilyPlanCopy.activeUntil,
            values: {'v0': _date(plan.validUntil!)},
          )
        else
          _text(switch (plan.active) {
            true => FamilyPlanCopy.active,
            false => FamilyPlanCopy.inactive,
            null => FamilyPlanCopy.activeUnknown,
          }),
        _text(
          FamilyPlanCopy.places,
          values: {'v0': plan.members.length, 'v1': plan.places},
        ),
        for (final (index, seat) in plan.members.indexed)
          ..._seat(index + 1, seat),
        if (allowed &&
            plan.active != false &&
            plan.members.length < plan.places) ...[
          const Divider(),
          TextField(
            key: const Key('family-label'),
            controller: _label,
            enabled: !_busy,
            maxLength: 40,
            decoration: InputDecoration(
              label: Text(
                uiText(context, FamilyPlanCopy.labelField),
                maxLines: 3,
              ),
            ),
          ),
          FilledButton(
            key: const Key('family-invite'),
            onPressed: _busy
                ? null
                : () => _change(() => widget.client.invite(_label.text)),
            child: Text(uiText(context, FamilyPlanCopy.invite)),
          ),
        ],
      ],
      if (!allowed && (mayJoin || plan != null)) ...[
        const SizedBox(height: OstinatoSpace.md),
        _text(
          status.join == FamilyJoin.ageRequired
              ? FamilyPlanCopy.ageRequired
              : FamilyPlanCopy.restricted,
        ),
        if (status.join == FamilyJoin.ageRequired &&
            widget.accountPageBuilder != null)
          FilledButton(
            key: const Key('family-open-account'),
            onPressed: _busy ? null : _openAccount,
            child: Text(uiText(context, FamilyPlanCopy.openAccount)),
          ),
      ],
      if (allowed && mayJoin) ...[
        _heading(FamilyPlanCopy.joinTitle),
        if (status.ownSubscription) _text(FamilyPlanCopy.ownSubscription),
        TextField(
          key: const Key('family-code'),
          controller: _code,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          textDirection: TextDirection.ltr,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: uiText(context, FamilyPlanCopy.codeField),
          ),
        ),
        const SizedBox(height: OstinatoSpace.sm),
        ValueListenableBuilder(
          valueListenable: _code,
          builder: (context, value, _) => FilledButton(
            key: const Key('family-join'),
            onPressed: _busy || value.text.trim().isEmpty
                ? null
                : () => _change(() => widget.client.join(_code.text)),
            child: Text(uiText(context, FamilyPlanCopy.join)),
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final invite = _invite;
    final notice = _notice;
    final account = MotionAccountLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(uiText(context, FamilyPlanCopy.title))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OstinatoSpace.xlMinus),
          children: [
            if (_busy) const OstinatoBusyBar(),
            _text(FamilyPlanCopy.intro),
            if (notice != null)
              Semantics(liveRegion: true, child: _text(notice)),
            if (invite != null) ...[
              _text(FamilyPlanCopy.codeNote),
              SelectableText(
                invite.code,
                key: const Key('family-invite-code'),
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              OutlinedButton(
                key: const Key('family-copy-code'),
                onPressed: () => _copy(invite.code),
                child: Text(uiText(context, FamilyPlanCopy.copyCode)),
              ),
            ],
            if (status != null) ..._body(status),
            if (status == null && !_busy && _same)
              OutlinedButton(
                key: const Key('family-retry'),
                onPressed: _load,
                child: Text(uiText(context, FamilyPlanCopy.retry)),
              ),
            const SizedBox(height: OstinatoSpace.lg),
            _text(FamilyPlanCopy.restoreNote),
            OutlinedButton(
              key: const Key('family-restore'),
              onPressed: _busy || !_same
                  ? null
                  : () => Navigator.of(context).pop(FamilyPlanExit.restore),
              child: Text(account.text(MotionAccountString.restorePurchases)),
            ),
            TextButton(
              key: const Key('family-cancel-help'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const CancelHelpScreen(),
                ),
              ),
              child: Text(uiText(context, FamilyPlanCopy.helpLink)),
            ),
          ],
        ),
      ),
    );
  }
}
