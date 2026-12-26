import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_locale.dart';
import '../auth_callback_failure_notice.dart' show aboveGateScope;
import '../design/ostinato_tokens.dart';
import '../ui_copy.dart';
import 'account_removal_copy.dart';
import 'removal_receipt.dart';

/// Shows the waiting receipt over the whole app. It is outside the app's own
/// navigator: routes are closed when an account goes, this must stay.
final class RemovalReceiptHost extends StatefulWidget {
  const RemovalReceiptHost({
    super.key,
    required this.receipts,
    required this.child,
  });

  final RemovalReceipts receipts;
  final Widget child;

  @override
  State<RemovalReceiptHost> createState() => _RemovalReceiptHostState();
}

final class _RemovalReceiptHostState extends State<RemovalReceiptHost>
    with WidgetsBindingObserver {
  final _below = FocusNode(debugLabel: 'below the removal receipt');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.receipts.addListener(_changed);
    _holdBack();
  }

  @override
  void didUpdateWidget(RemovalReceiptHost old) {
    super.didUpdateWidget(old);
    if (identical(old.receipts, widget.receipts)) return;
    old.receipts.removeListener(_changed);
    widget.receipts.addListener(_changed);
    _holdBack();
  }

  @override
  void dispose() {
    _below.dispose();
    widget.receipts.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _changed() {
    // No keyboard of a field below stays open.
    if (widget.receipts.value != null) {
      FocusManager.instance.primaryFocus?.unfocus();
      _holdBack();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusBelow());
    }
    setState(() {});
  }

  /// The keys of a keyboard work on the page below again.
  void _focusBelow() {
    if (!mounted || widget.receipts.value != null) return;
    _below.descendants
        .whereType<FocusScopeNode>()
        .where((scope) => scope.canRequestFocus)
        .lastOrNull
        ?.requestFocus();
  }

  /// Android asks the app about "back" only while the app says it wants it. The
  /// navigators below say no as soon as they are on their first page, so this
  /// is said again after every frame while a receipt is open. Afterwards it
  /// stays said until the next navigation: back still leaves the app.
  void _holdBack([Duration? _]) {
    if (!mounted || widget.receipts.value == null) return;
    scheduleMicrotask(() => SystemNavigator.setFrameworkHandlesBack(true));
    WidgetsBinding.instance.addPostFrameCallback(_holdBack);
  }

  /// The back button closes the receipt, not the page below it.
  @override
  Future<bool> didPopRoute() async {
    if (widget.receipts.value == null) return false;
    widget.receipts.dismiss();
    return true;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) =>
      widget.receipts.value != null;

  @override
  void handleCommitBackGesture() => widget.receipts.dismiss();

  @override
  Widget build(BuildContext context) {
    final receipt = widget.receipts.value;
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        // Without motion the pages have no back gesture of their own, which
        // Android would carry out together with the one of the receipt.
        MediaQuery(
          data:
              receipt == null || defaultTargetPlatform != TargetPlatform.android
              ? MediaQuery.of(context)
              : MediaQuery.of(context).copyWith(disableAnimations: true),
          child: Focus(
            focusNode: _below,
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            descendantsAreFocusable: receipt == null,
            child: widget.child,
          ),
        ),
        if (receipt != null)
          BlockSemantics(
            child: aboveGateScope(
              context,
              // Above every app shell, so the keys of a keyboard come from here.
              Shortcuts(
                shortcuts: WidgetsApp.defaultShortcuts,
                child: Actions(
                  actions: WidgetsApp.defaultActions,
                  child: FocusScope(
                    autofocus: true,
                    child: _Receipt(
                      key: ObjectKey(receipt),
                      receipt: receipt,
                      onClose: widget.receipts.dismiss,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The lines of [receipt] as they are shown and copied.
List<String> removalReceiptLines(BuildContext context, RemovalReceipt receipt) {
  if (receipt.kind == RemovalKind.fileLeft) {
    return [uiText(context, AccountRemovalCopy.unfinished)];
  }
  final format = MaterialLocalizations.of(context);
  final at = receipt.at.toLocal();
  final time = format.formatTimeOfDay(
    TimeOfDay.fromDateTime(at),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final number = receipt.number;
  final deleted = receipt.kind == RemovalKind.accountDeleted;
  String line(UiCopy copy, [String? value]) =>
      uiText(context, copy, values: value == null ? const {} : {'v0': value});
  return [
    if (receipt.finished)
      line(AccountRemovalCopy.date, '${format.formatShortDate(at)} $time'),
    if (number != null) line(AccountRemovalCopy.number, number),
    if (!receipt.finished) line(AccountRemovalCopy.unfinished),
    if (deleted) ...[
      line(AccountRemovalCopy.deletedWhat),
      line(AccountRemovalCopy.stays),
      line(AccountRemovalCopy.deletedReturn),
      line(AccountRemovalCopy.deletedSubscription),
      if (number != null) line(AccountRemovalCopy.numberUse),
    ] else ...[
      line(AccountRemovalCopy.removedWhat),
      line(AccountRemovalCopy.stays),
      line(AccountRemovalCopy.removedReturn),
    ],
  ];
}

final class _Receipt extends StatefulWidget {
  const _Receipt({super.key, required this.receipt, required this.onClose});

  final RemovalReceipt receipt;
  final VoidCallback onClose;

  @override
  State<_Receipt> createState() => _ReceiptState();
}

final class _ReceiptState extends State<_Receipt> {
  UiCopy? _copyResult;

  Future<void> _copy(String text) async {
    var result = AccountRemovalCopy.copied;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on Object {
      result = AccountRemovalCopy.copyFailed;
    }
    if (mounted) setState(() => _copyResult = result);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = uiText(context, switch (widget.receipt.kind) {
      RemovalKind.accountDeleted => AccountRemovalCopy.deletedTitle,
      RemovalKind.signedOut => AccountRemovalCopy.removedTitle,
      RemovalKind.fileLeft => AccountRemovalCopy.recentSignOut,
    });
    final lines = removalReceiptLines(context, widget.receipt);
    final copyResult = _copyResult;
    return Material(
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              key: const Key('removal-receipt'),
              padding: const EdgeInsets.all(OstinatoSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(title, style: text.headlineSmall),
                  ),
                  for (final line in lines) ...[
                    const SizedBox(height: OstinatoSpace.md),
                    Text(line, style: text.bodyLarge),
                  ],
                  // Nothing to keep in a notice.
                  if (widget.receipt.kind != RemovalKind.fileLeft) ...[
                    const SizedBox(height: OstinatoSpace.lg),
                    Text(
                      uiText(context, AccountRemovalCopy.notSaved),
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: OstinatoSpace.md),
                    OutlinedButton(
                      key: const Key('removal-receipt-copy'),
                      onPressed: () =>
                          _copy(['Ostinato', title, ...lines].join('\n')),
                      child: Text(uiText(context, AccountRemovalCopy.copy)),
                    ),
                  ],
                  if (copyResult != null) ...[
                    const SizedBox(height: OstinatoSpace.sm),
                    Semantics(
                      liveRegion: true,
                      child: Text(uiText(context, copyResult)),
                    ),
                  ],
                  const SizedBox(height: OstinatoSpace.sm),
                  FilledButton(
                    key: const Key('removal-receipt-close'),
                    onPressed: widget.onClose,
                    child: Text(localized(context, 'Close', 'Kapat')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
