import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Kartu yang bisa digeser horizontal (gaya "swipe deck"):
/// geser kanan = Hafal, geser kiri = Lupa. Ketuk tetap memanggil [onTap].
class SwipeableFlashcard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback onSwipeRight;
  final VoidCallback onSwipeLeft;

  /// Porsi lebar kartu yang harus dilewati agar kartu terlempar keluar.
  final double thresholdFraction;

  const SwipeableFlashcard({
    super.key,
    required this.child,
    required this.onSwipeRight,
    required this.onSwipeLeft,
    this.onTap,
    this.thresholdFraction = 0.3,
  });

  @override
  State<SwipeableFlashcard> createState() => _SwipeableFlashcardState();
}

class _SwipeableFlashcardState extends State<SwipeableFlashcard>
    with SingleTickerProviderStateMixin {
  static const double _flingVelocity = 900;
  static const double _maxTilt = 0.18; // radian (~10°)

  late final AnimationController _controller;
  Animation<double>? _animation;
  double _dx = 0;
  double _width = 1;
  bool _isFlying = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this)
      ..addListener(() {
        final anim = _animation;
        if (anim != null) setState(() => _dx = anim.value);
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    if (_isFlying) return;
    _controller.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_isFlying) return;
    setState(() => _dx += details.delta.dx);
  }

  void _onDragEnd(DragEndDetails details) {
    if (_isFlying) return;
    final velocity = details.primaryVelocity ?? 0;
    final passedThreshold = _dx.abs() >= _width * widget.thresholdFraction;
    final flung =
        velocity.abs() >= _flingVelocity &&
        velocity.sign == _dx.sign &&
        _dx != 0;

    if (passedThreshold || flung) {
      _flyOff(_dx > 0);
    } else {
      _animateTo(0, const Duration(milliseconds: 220), Curves.easeOutBack);
    }
  }

  Future<void> _flyOff(bool toRight) async {
    _isFlying = true;
    final target = (toRight ? 1 : -1) * _width * 1.5;
    await _animateTo(target, const Duration(milliseconds: 200), Curves.easeIn);
    if (!mounted) return;
    if (toRight) {
      widget.onSwipeRight();
    } else {
      widget.onSwipeLeft();
    }
    if (!mounted) return;
    setState(() {
      _dx = 0;
      _isFlying = false;
    });
  }

  Future<void> _animateTo(double target, Duration duration, Curve curve) {
    _animation = Tween<double>(
      begin: _dx,
      end: target,
    ).animate(CurvedAnimation(parent: _controller, curve: curve));
    _controller.duration = duration;
    return _controller.forward(from: 0).orCancel.catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final progress = (_dx / (_width * widget.thresholdFraction)).clamp(
          -1.0,
          1.0,
        );
        final angle = progress * _maxTilt;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _isFlying ? null : widget.onTap,
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          child: Transform.translate(
            offset: Offset(_dx, 0),
            child: Transform.rotate(
              angle: angle,
              alignment: Alignment.bottomCenter,
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  widget.child,
                  if (progress > 0)
                    Positioned(
                      top: 22,
                      left: 22,
                      child: _SwipeHint(
                        label: 'Hafal',
                        icon: Icons.check_rounded,
                        color: StudySnapColors.success,
                        tint: StudySnapColors.successTint,
                        opacity: progress.abs(),
                        tilt: -0.2,
                      ),
                    ),
                  if (progress < 0)
                    Positioned(
                      top: 22,
                      right: 22,
                      child: _SwipeHint(
                        label: 'Lupa',
                        icon: Icons.close_rounded,
                        color: StudySnapColors.danger,
                        tint: StudySnapColors.dangerTint,
                        opacity: progress.abs(),
                        tilt: 0.2,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SwipeHint extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final Color tint;
  final double opacity;
  final double tilt;

  const _SwipeHint({
    required this.label,
    required this.icon,
    required this.color,
    required this.tint,
    required this.opacity,
    required this.tilt,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Opacity(
        opacity: math.min(1, opacity * 1.4),
        child: Transform.rotate(
          angle: tilt,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color, width: 2.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
