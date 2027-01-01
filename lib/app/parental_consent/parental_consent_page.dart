import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart'
    show motionAlpha2Country, motionStorefrontCountry;

import '../design/busy.dart';
import '../design/large_text.dart';
import '../design/ostinato_tokens.dart';
import '../sensitive_screen/sensitive_screen_guard.dart';
import '../ui_copy.dart';
import 'age_rules.dart';
import 'parental_consent_controller.dart';
import 'parental_consent_copy.dart';

/// Under-13 parent-approval screen (ADR-008 §3). Reached only from Core's
/// `onUnderThirteen` hand-off, and when a device on this path tries another
/// age; both exist only with the parent path open, which no build has: only tests
/// reach this page (O2-091). No raw audio or video is touched.
class ParentalConsentPage extends StatefulWidget {
  const ParentalConsentPage({
    super.key,
    required this.controller,
    this.clock = ageToday,
    this.answeredOn,
    this.countryCode,
    this.storefrontCountry = motionStorefrontCountry,
  });

  final ParentalConsentController controller;
  final DateTime Function() clock;

  /// The day "under 13" was the answer on this device; null when unknown.
  final DateTime? answeredOn;

  /// Test hook; null reads the store account's region, then the device's: the
  /// same order as Core's account page. Unknown stays unknown and gets Core's
  /// strict default.
  final String? countryCode;
  final Future<String?> Function() storefrontCountry;

  @override
  State<ParentalConsentPage> createState() => _ParentalConsentPageState();
}

class _ParentalConsentPageState extends State<ParentalConsentPage> {
  final _parentEmail = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  int? _month;
  int? _year;
  String? _dateNotice;

  ParentalConsentController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _c.load();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    _parentEmail.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<String?> _country() async {
    final explicit = motionAlpha2Country(widget.countryCode);
    if (explicit != null) return explicit;
    String? store;
    try {
      store = motionAlpha2Country(await widget.storefrontCountry());
    } on Object {
      store = null;
    }
    return store ??
        motionAlpha2Country(
          WidgetsBinding.instance.platformDispatcher.locale.countryCode,
        );
  }

  Future<void> _create() async {
    final year = _year;
    final month = _month;
    final notice = year == null || month == null
        ? MotionAccountLocalizations.of(
            context,
          ).text(MotionAccountString.ageRequired)
        // A parent's approval is for the child it was asked for.
        : fitsParentRequest(
            year,
            month,
            widget.clock(),
            answeredOn: widget.answeredOn,
          )
        ? null
        : uiText(context, ParentalConsentCopy.checkBirthDate);
    setState(() => _dateNotice = notice);
    if (notice != null) return;
    final country = await _country();
    if (!mounted) return;
    final ok = await _c.createAccount(
      email: _email.text,
      password: _password.text,
      age: MotionAgeDeclaration(
        birthYear: year!,
        birthMonth: month!,
        countryCode: country,
        policyVersion: MotionAgePolicy.version,
      ),
    );
    if (ok && mounted) Navigator.of(context).maybePop();
  }

  /// A field with its name. A name in the field's edge has one line and is cut
  /// there; with large text it stands above the field (O2-080).
  List<Widget> _named(
    String label,
    Widget Function(InputDecoration decoration) field,
  ) => largeText(context)
      ? [
          const SizedBox(height: OstinatoSpace.md),
          ExcludeSemantics(child: Text(label)),
          Semantics(label: label, child: field(const InputDecoration())),
        ]
      : [field(InputDecoration(labelText: label))];

  /// A number to choose.
  List<Widget> _choice({
    required String label,
    required int? value,
    required Iterable<int> values,
    required ValueChanged<int?> onChanged,
  }) => _named(
    label,
    (decoration) => DropdownButtonFormField<int>(
      initialValue: value,
      decoration: decoration,
      // The dense height scales font size times line height as one number. On
      // Android a number that big grows less than the text: 36 for a line of 42.
      isDense: !hugeText(context),
      items: [
        for (final v in values) DropdownMenuItem(value: v, child: Text('$v')),
      ],
      onChanged: onChanged,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final core = MotionAccountLocalizations.of(context);
    String t(MotionAccountString key) => core.text(key);
    final phase = _c.phase;
    final noticeText = switch (_c.notice) {
      ConsentNotice.none => null,
      ConsentNotice.tooSoon => t(MotionAccountString.consentTooSoon),
      ConsentNotice.dailyLimit => uiText(
        context,
        ParentalConsentCopy.dailyLimit,
      ),
      ConsentNotice.invalidEmail => t(MotionAccountString.consentEmailInvalid),
      ConsentNotice.unavailable => uiText(
        context,
        ParentalConsentCopy.unavailable,
      ),
    };
    final children = <Widget>[
      if (phase == ConsentPhase.loading || _c.busy) const OstinatoBusyBar(),
      if (phase == ConsentPhase.needParentEmail ||
          phase == ConsentPhase.expired ||
          phase == ConsentPhase.pending) ...[
        Text(t(MotionAccountString.parentalConsentNeeded)),
        const SizedBox(height: OstinatoSpace.md),
        if (phase == ConsentPhase.expired)
          Text(t(MotionAccountString.consentExpired)),
        if (phase == ConsentPhase.pending)
          Text(t(MotionAccountString.consentPending)),
        const SizedBox(height: OstinatoSpace.md),
        TextField(
          controller: _parentEmail,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(
            labelText: t(MotionAccountString.parentEmail),
          ),
        ),
        const SizedBox(height: OstinatoSpace.md),
        FilledButton(
          onPressed: _c.busy
              ? null
              : () => _c.sendParentEmail(_parentEmail.text),
          child: Text(t(MotionAccountString.sendConsentRequest)),
        ),
        if (phase == ConsentPhase.pending ||
            _c.notice == ConsentNotice.unavailable)
          TextButton(
            onPressed: _c.busy ? null : _c.refresh,
            child: Text(uiText(context, ParentalConsentCopy.checkApproval)),
          ),
      ],
      if (phase == ConsentPhase.unavailable) ...[
        Text(uiText(context, ParentalConsentCopy.unavailable)),
        TextButton(
          onPressed: _c.busy ? null : _c.refresh,
          child: Text(t(MotionAccountString.retry)),
        ),
      ],
      if (phase == ConsentPhase.denied)
        Text(uiText(context, ParentalConsentCopy.denied)),
      if (phase == ConsentPhase.approved) ...[
        Text(uiText(context, ParentalConsentCopy.approved)),
        const SizedBox(height: OstinatoSpace.md),
        ..._named(
          t(MotionAccountString.email),
          (decoration) => TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: decoration,
          ),
        ),
        ..._named(
          t(MotionAccountString.password),
          (decoration) => TextField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: decoration,
          ),
        ),
        ..._choice(
          label: t(MotionAccountString.birthMonth),
          value: _month,
          values: [for (var m = 1; m <= 12; m++) m],
          onChanged: (v) => setState(() => _month = v),
        ),
        ..._choice(
          label: t(MotionAccountString.birthYear),
          value: _year,
          values: parentRequestBirthYears(widget.clock()),
          onChanged: (v) => setState(() => _year = v),
        ),
        if (_dateNotice case final notice?) ...[
          const SizedBox(height: OstinatoSpace.md),
          Text(notice, key: const ValueKey('birth-date-notice')),
        ],
        const SizedBox(height: OstinatoSpace.md),
        FilledButton(
          onPressed: _c.busy ? null : _create,
          child: Text(t(MotionAccountString.createAccount)),
        ),
      ],
      if (noticeText != null) ...[
        const SizedBox(height: OstinatoSpace.md),
        Text(noticeText, key: const ValueKey('consent-notice')),
      ],
    ];
    // OST-203: veli e-postası ve şifre alanları son uygulamalar görüntüsünde
    // görünmez.
    return SensitiveScreenGuard(
      child: Scaffold(
        appBar: AppBar(title: Text(t(MotionAccountString.accountTitle))),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(OstinatoSpace.lg),
            children: children,
          ),
        ),
      ),
    );
  }
}
