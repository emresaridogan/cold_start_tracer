import 'package:flutter/widgets.dart';

import '../controllers/ttfd_controller.dart';

/// Exposes [TtfdController] to descendant widgets without coupling to data layer.
final class TtfdScope extends InheritedNotifier<TtfdController> {
  const TtfdScope({
    super.key,
    required TtfdController controller,
    required super.child,
  }) : super(notifier: controller);

  static TtfdController? maybeOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<TtfdScope>();
    return scope?.notifier;
  }

  static TtfdController? readOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<TtfdScope>();
    return scope?.notifier;
  }
}
