import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The mark of the app: three arms that wind into a centre.
///
/// It is also the app's activity light. While the model writes, it turns at a
/// speed that follows [tokensPerSecond], and while a model loads, the arms
/// grow with [progress].
class VortexMark extends StatefulWidget {
  final double size;
  final Color? color;

  /// How much of the arms to draw, from 0 to 1.
  final double progress;
  final bool isTurning;
  final double tokensPerSecond;

  const VortexMark({
    super.key,
    this.size = 32,
    this.color,
    this.progress = 1,
    this.isTurning = false,
    this.tokensPerSecond = 0,
  });

  @override
  State<VortexMark> createState() => _VortexMarkState();
}

class _VortexMarkState extends State<VortexMark> {
  /// Half of the usual 60 pictures a second. It still looks smooth, and more
  /// of the processor is left for the model.
  static const _frame = Duration(milliseconds: 33);

  final _angle = ValueNotifier<double>(0);
  final _clock = Stopwatch();
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(VortexMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  void _update() {
    final turn =
        widget.isTurning &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (turn && _timer == null) {
      _clock
        ..reset()
        ..start();
      _timer = Timer.periodic(_frame, (_) => _turn());
    } else if (!turn) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _turn() {
    final seconds = _clock.elapsedMicroseconds / 1e6;
    _clock.reset();
    // A slow model turns it gently, and 60 tokens a second turn it twice.
    final turnsPerSecond = (widget.tokensPerSecond / 30).clamp(0.25, 2.0);
    _angle.value =
        (_angle.value + seconds * turnsPerSecond * 2 * pi) % (2 * pi);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _angle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: VortexPainter(
            color: widget.color ?? context.c.accent,
            faded: context.c.line,
            progress: widget.progress,
            angle: _angle,
          ),
        ),
      ),
    );
  }
}

class VortexPainter extends CustomPainter {
  final Color color;
  final Color faded;
  final double progress;
  final ValueNotifier<double> angle;

  VortexPainter({
    required this.color,
    required this.faded,
    required this.progress,
    required this.angle,
  }) : super(repaint: angle);

  static const _arms = 3;
  static const _steps = 40;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(angle.value);
    final radius = size.shortestSide / 2;
    for (var arm = 0; arm < _arms; arm++) {
      canvas.save();
      canvas.rotate(arm * 2 * pi / _arms);
      if (progress < 1) {
        canvas.drawPath(_arm(radius, 1), Paint()..color = faded);
      }
      if (progress > 0) {
        canvas.drawPath(
          _arm(radius, progress.clamp(0.0, 1.0)),
          Paint()..color = color,
        );
      }
      canvas.restore();
    }
  }

  /// One arm, which is thickest in the middle and pointed at both ends.
  Path _arm(double radius, double part) {
    final outer = <Offset>[];
    final inner = <Offset>[];
    for (var i = 0; i <= _steps; i++) {
      final t = i / _steps * part;
      final angle = t * 1.35 * pi;
      final distance = radius * (0.10 + 0.86 * pow(t, 0.85));
      final half = radius * 0.17 * sin(pi * pow(t, 0.8)) + radius * 0.01;
      final direction = Offset(cos(angle), sin(angle));
      outer.add(direction * min(distance + half, radius));
      inner.add(direction * max(distance - half, 0));
    }
    return Path()..addPolygon([...outer, ...inner.reversed], true);
  }

  @override
  bool shouldRepaint(VortexPainter old) =>
      old.color != color || old.progress != progress || old.faded != faded;
}
