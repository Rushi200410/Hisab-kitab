import 'dart:async';

import 'package:flutter/foundation.dart';

/// Offline writes are fire-and-forget; if the server later rejects one (rules,
/// quota, ...) the failure would otherwise be invisible. This surfaces it.
class WriteErrors {
  WriteErrors._();
  static final StreamController<String> _c =
      StreamController<String>.broadcast();
  static Stream<String> get stream => _c.stream;
  static void report(String message) => _c.add(message);
}

/// Fire a Firestore write without awaiting it (see GroupRepository docs) while
/// still reporting failures to the user.
void fireWrite(Future<void> f, String what) {
  unawaited(
    f.catchError((Object e) {
      debugPrint('Write "$what" failed: $e');
      WriteErrors.report(
        'A change could not be saved ($what). It may have been edited by someone else in the meantime: reopen it and try again.',
      );
    }),
  );
}
