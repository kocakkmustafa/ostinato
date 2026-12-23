import 'package:flutter/material.dart';

import '../design/ostinato_tokens.dart';

/// OST-097 (DEN-AE-14): what the three stage layers (Another practice, My
/// path, Setup / Device) share. It gives the layer
///  - a screen-reader name and a route scope (`scopesRoute` + `namesRoute`,
///    the layer's own visible title, no new copy), and the dismiss gesture
///    (iOS two-finger Z) from any row;
///  - ONE visible Close button, 48x48, at the end side (it mirrors in a
///    right-to-left locale), labelled with Flutter's own localized "Close".
///    It is the only accessible Close: the invisible scrim around the layer
///    stays out of the semantics tree;
///  - the focus scope the stage hands over, so Tab stays inside the layer.
class StageLayerChrome extends StatelessWidget {
  const StageLayerChrome({
    super.key,
    required this.name,
    required this.onClose,
    required this.scope,
    required this.closeFocus,
    required this.child,
  });

  /// The title the layer shows (the layer's accessible name).
  final String name;
  final VoidCallback onClose;

  /// The layer's focus scope (owned by the stage).
  final FocusScopeNode scope;

  /// Focus node of the Close button (owned by the stage, which opens a layer
  /// on its first real item, not on Close).
  final FocusNode closeFocus;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final label = MaterialLocalizations.of(context).closeButtonLabel;
    return Semantics(
      key: const Key('stage-layer-root'),
      container: true,
      explicitChildNodes: true,
      scopesRoute: true,
      namesRoute: true,
      label: name,
      onDismiss: onClose,
      // OST-098 D3: Esc (the framework's default DismissIntent shortcut)
      // closes the layer while focus is inside it, like Close. Nothing else is
      // bound here, so with no layer open (or focus in another route) Esc is
      // untouched.
      child: Actions(
        actions: <Type, Action<Intent>>{
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              onClose();
              return null;
            },
          ),
        },
        child: FocusScope(
          node: scope,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: OstinatoSpace.sm,
                    top: OstinatoSpace.xs,
                  ),
                  child: Semantics(
                    key: const Key('stage-layer-close'),
                    container: true,
                    excludeSemantics: true,
                    button: true,
                    label: label,
                    onTap: onClose,
                    onDismiss: onClose,
                    child: SizedBox.square(
                      dimension: OstinatoSize.touch,
                      child: IconButton(
                        focusNode: closeFocus,
                        onPressed: onClose,
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
