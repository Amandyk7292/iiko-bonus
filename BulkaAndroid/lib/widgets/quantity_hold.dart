import 'dart:async';
import 'package:flutter/material.dart';

class QuantityHold extends StatefulWidget {
  const QuantityHold({
    super.key,
    required this.value,
    required this.step,
    required this.builder,
  });
  final num value;
  final VoidCallback? step;
  final Widget Function(VoidCallback?) builder;
  @override
  State<QuantityHold> createState() => _QuantityHoldState();
}

class _QuantityHoldState extends State<QuantityHold>
    with WidgetsBindingObserver {
  Timer? timer;
  int? pointer;
  num? pending;
  int repeats = 0;
  bool suppress = false;
  Offset origin = Offset.zero;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) stop();
  }

  void stop() {
    timer?.cancel();
    pointer = null;
    scheduleMicrotask(() {
      if (pointer == null) suppress = false;
    });
  }

  @override
  void dispose() {
    stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(QuantityHold old) {
    super.didUpdateWidget(old);
    if (widget.step == null) stop();
  }

  void tick() {
    if (!mounted ||
        pointer == null ||
        widget.step == null ||
        ModalRoute.of(context)?.isCurrent == false ||
        !TickerMode.of(context)) {
      stop();
      return;
    }
    // Wait for the previous quantity to render before requesting another step.
    if (pending == widget.value) {
      timer = Timer(const Duration(milliseconds: 40), tick);
      return;
    }
    pending = widget.value;
    final delay = repeats == 0
        ? 400
        : repeats < 4
        ? 180
        : repeats < 9
        ? 115
        : repeats < 16
        ? 80
        : 55;
    repeats++;
    timer = Timer(Duration(milliseconds: delay), tick);
    widget.step!();
  }

  void end(PointerEvent e) {
    if (pointer == e.pointer) stop();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (e.buttons != 1 || pointer != null || widget.step == null) return;
      pointer = e.pointer;
      origin = e.position;
      repeats = 0;
      pending = null;
      suppress = true;
      tick();
    },
    onPointerMove: (e) {
      if ((origin - e.position).distance > 18) end(e);
    },
    onPointerCancel: end,
    onPointerUp: end,
    child: widget.builder(
      widget.step == null
          ? null
          : () {
              if (!suppress) widget.step?.call();
            },
    ),
  );
}
