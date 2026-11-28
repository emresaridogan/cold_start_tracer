import 'package:flutter/widgets.dart';

import '../controllers/ttfd_controller.dart';
import 'ttfd_scope.dart';

/// Marks TTFD after the first rendered frame where [isDataReady] is true.
final class TtfdBoundary extends StatefulWidget {
  const TtfdBoundary({
    super.key,
    required this.isDataReady,
    required this.child,
    this.controller,
    this.spanName,
  });

  final bool isDataReady;
  final Widget child;
  final TtfdController? controller;
  final String? spanName;

  @override
  State<TtfdBoundary> createState() => _TtfdBoundaryState();
}

class _TtfdBoundaryState extends State<TtfdBoundary> {
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _scheduleIfReady();
  }

  @override
  void didUpdateWidget(covariant TtfdBoundary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isDataReady && widget.isDataReady) {
      _scheduled = false;
      _scheduleIfReady();
    } else if (oldWidget.isDataReady && !widget.isDataReady) {
      _scheduled = false;
    }
  }

  void _scheduleIfReady() {
    if (!widget.isDataReady || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.isDataReady) return;
      final resolved = widget.controller ?? TtfdScope.readOf(context);
      resolved?.markReady(spanName: widget.spanName);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
