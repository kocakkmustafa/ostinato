import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../age_gate_store.dart';
import '../parental_consent/consent_token_store.dart';
import '../under_thirteen_store.dart';

/// True on a device that is restricted: an under-13 block (`AgeGateStore`), a
/// parental consent still waiting (a wait token exists, damaged or not), a
/// refusal not yet settled, or "under 13" was once the answer here (O2-057),
/// also after an approval: a child's device sends none. Any failure to read counts as restricted: no send.
Future<bool> deviceIsRestricted({Directory? directory}) async {
  try {
    final root = directory ?? await getApplicationSupportDirectory();
    final tokens = ConsentTokenStore(directory: root);
    return await AgeGateStore(directory: root).read() ||
        await tokens.started() ||
        await tokens.deniedSeen() ||
        (await UnderThirteenStore(directory: root).read()).given;
  } on Object {
    return true;
  }
}
