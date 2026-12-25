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
  NavigatorState? found;
  void visit(Element e) {
    if (found != null) return;
    if (e is StatefulElement && e.state is NavigatorState) {
      if (e.getInheritedWidgetOfExactType<AccountScope>() != null) {
        found = e.state as NavigatorState;
        return;
      }
    }
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}
