import 'package:flutter/widgets.dart';

import '../data/pond_store.dart';

/// Hands the log down the widget tree and rebuilds screens when it changes.
class PondScope extends InheritedNotifier<PondStore> {
  const PondScope({
    required PondStore super.notifier,
    required super.child,
    super.key,
  });

  static PondStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<PondScope>()
        ?.notifier;
    assert(store != null, 'No PondScope above this widget');
    return store!;
  }
}
