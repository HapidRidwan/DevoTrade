import 'package:flutter/material.dart';

/// Dark placeholder base used by loading skeletons.
const Color kSkeletonBase = Color(0xFF1C2330);
const Color kSkeletonRaised = Color(0xFF252E3D);

/// Lightweight dependency-free shimmer: an [AnimationController] drives a
/// translating highlight over its child via [ShaderMask].
class Shimmer extends StatefulWidget {
  final Widget child;
  final bool active;
  final Duration duration;

  const Shimmer({
    super.key,
    required this.child,
    this.active = true,
    this.duration = const Duration(milliseconds: 1300),
  });

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _controller.repeat();
    } else if (!widget.active && oldWidget.active) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    if (!widget.active) return child;
    return AnimatedBuilder(
      animation: _controller,
      child: child,
      builder: (context, animatedChild) {
        final slide = _controller.value * 2.0 - 1.0;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Color(0x00FFFFFF),
                Color(0x22FFFFFF),
                Color(0x00FFFFFF),
              ],
              stops: const [0.36, 0.5, 0.64],
              transform: _SlidingGradientTransform(
                offset: bounds.width * slide,
              ),
            ).createShader(bounds);
          },
          child: animatedChild,
        );
      },
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  const _SlidingGradientTransform({required this.offset});

  final double offset;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(offset, 0, 0);
  }
}

/// A rounded skeleton pill for compact loading placeholders.
class ShimmerPill extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  final Color color;
  final bool active;

  const ShimmerPill({
    super.key,
    this.width,
    this.height = 10,
    this.radius = 4,
    this.color = kSkeletonBase,
    this.active = true,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    if (!active) return box;
    return Shimmer(child: box);
  }
}
