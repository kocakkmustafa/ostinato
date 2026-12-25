// The app's own navigator, for the trial and measuring apps in `tool/`.
import 'package:flutter/widgets.dart';
import 'package:ostinato/app/account_connection.dart';

/// The navigator under the account, once the app stands: the loading page's
/// own stands outside it.
Future<NavigatorState> appNavigator({
  Future<void> Function(Duration) wait = Future<void>.delayed,
}) async {
  for (var i = 0; i < 1200; i++) {
    await wait(const Duration(milliseconds: 100));
    if (_find() case final found?) return found;
  }
  throw StateError('the app did not stand after two minutes');
}

NavigatorState? _find() {
  final at = elementUnder(
    WidgetsBinding.instance.rootElement,
    (e) =>
        e is StatefulElement &&
        e.state is NavigatorState &&
        e.getInheritedWidgetOfExactType<AccountScope>() != null,
  );
  return (at as StatefulElement?)?.state as NavigatorState?;
}

/// The first element from [from] down that is [wanted], itself included.
Element? elementUnder(Element? from, bool Function(Element) wanted) {
  if (from == null || wanted(from)) return from;
  Element? found;
  from.visitChildren((e) => found ??= elementUnder(e, wanted));
  return found;
}
