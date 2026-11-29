import 'package:flutter/widgets.dart';

import '../controllers/ttfd_controller.dart';

/// Exposes [TtfdController] to descendant widgets without coupling to data layer.
final class TtfdScope extends InheritedNotifier<TtfdController> {
  /// Provides [controller] to [child].
  const TtfdScope({
    super.key,
    required TtfdController controller,
    required super.child,
  }) : super(notifier: controller);

  /// Nearest controller; rebuilds the caller when it changes.
  static TtfdController? maybeOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<TtfdScope>();
    return scope?.notifier;
  }

  /// Nearest controller without subscribing to changes.
  static TtfdController? readOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<TtfdScope>();
    return scope?.notifier;
  }
}
