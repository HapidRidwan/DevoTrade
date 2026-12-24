import 'package:flutter/material.dart';

import '../core/app_theme.dart';

const Color _kSkeletonBase = Color(0xFF161D28);
const Color _kSkeletonHighlight = Color(0xFF232E3E);

/// Lightweight, dependency-free shimmer animation wrapped in a
/// [RepaintBoundary] so it runs smoothly on mid/entry-level Android devices
/// like Infinix X6532. Only animate when [active] is true.
class SkeletonShimmer extends StatefulWidget {
  final Widget child;
  final bool active;
  final Duration duration;

  const SkeletonShimmer({
    super.key,
    required this.child,
    this.active = true,
    this.duration = const Duration(milliseconds: 1200),
  });

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant SkeletonShimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _ctrl.repeat();
    } else if (!widget.active && oldWidget.active) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        child: widget.child,
        builder: (_, child) {
          final slide = _ctrl.value * 2.4 - 1.2;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Color(0x00FFFFFF),
                Color(0x28FFFFFF),
                Color(0x00FFFFFF),
              ],
              stops: const [0.35, 0.5, 0.65],
              transform: _SlideTransform(bounds.width * slide),
            ).createShader(bounds),
            child: child,
          );
        },
      ),
    );
  }
}

class _SlideTransform extends GradientTransform {
  final double dx;
  const _SlideTransform(this.dx);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, 0, 0);
}

/// Rectangular skeleton block with rounded corners.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  final Color color;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 6,
    this.color = _kSkeletonBase,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Compact horizontal bar placeholder for text lines.
class SkeletonBar extends StatelessWidget {
  final double widthFactor;
  final double height;

  const SkeletonBar({
    super.key,
    this.widthFactor = 1.0,
    this.height = 10,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: widthFactor,
        child: SkeletonBox(height: height, radius: height / 2),
      ),
    );
  }
}

/// Reusable dark card skeleton suitable for signal rows, stats, or forms.
class SkeletonCard extends StatelessWidget {
  final double height;
  final EdgeInsetsGeometry margin;
  final int lines;

  const SkeletonCard({
    super.key,
    this.height = 84,
    this.margin = const EdgeInsets.only(bottom: 8),
    this.lines = 3,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      margin: margin,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSurface,
        border: Border.all(color: kBorder, width: 1),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: const [
              SkeletonBox(width: 48, height: 18, radius: 5, color: _kSkeletonHighlight),
              SizedBox(width: 6),
              SkeletonBox(width: 58, height: 18, radius: 5),
              Spacer(),
              SkeletonBox(width: 52, height: 12, radius: 4),
            ],
          ),
          if (lines >= 2) ...[
            const SizedBox(height: 10),
            const SkeletonBar(widthFactor: 0.88, height: 11),
          ],
          if (lines >= 3) ...[
            const SizedBox(height: 8),
            const SkeletonBar(widthFactor: 0.56, height: 9),
          ],
        ],
      ),
    );
  }
}

/// Skeleton that mirrors an expanded signal card: badge row, price-level row,
/// result strip and action buttons.
class SignalCardSkeleton extends StatelessWidget {
  const SignalCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurface,
        border: Border.all(color: kBorder, width: 1),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              SkeletonBox(width: 46, height: 20, radius: kRadiusPill, color: _kSkeletonHighlight),
              SizedBox(width: 6),
              SkeletonBox(width: 62, height: 20, radius: kRadiusPill),
              SizedBox(width: 8),
              SkeletonBox(width: 40, height: 12, radius: 4),
              Spacer(),
              SkeletonBox(width: 76, height: 12, radius: 4),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                const Expanded(child: SkeletonBox(height: 34, radius: 10)),
              ],
            ],
          ),
          const SizedBox(height: 8),
          const SkeletonBox(height: 22, radius: 8),
          const SizedBox(height: 12),
          Row(
            children: const [
              Expanded(child: SkeletonBox(height: 34, radius: kRadiusSm)),
              SizedBox(width: 8),
              Expanded(child: SkeletonBox(height: 34, radius: kRadiusSm)),
              SizedBox(width: 8),
              Expanded(child: SkeletonBox(height: 34, radius: kRadiusSm)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Skeleton for the 6-tile journal statistics grid.
class StatsGridSkeleton extends StatelessWidget {
  const StatsGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.48,
      children: [
        for (var i = 0; i < 6; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: BoxDecoration(
              color: kElevated.withValues(alpha: 0.75),
              border: Border.all(color: kBorder, width: 1),
              borderRadius: BorderRadius.circular(kRadiusSm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                SkeletonBox(width: 48, height: 9, radius: 4),
                SizedBox(height: 7),
                SkeletonBox(width: 62, height: 14, radius: 4, color: _kSkeletonHighlight),
              ],
            ),
          ),
      ],
    );
  }
}

/// Skeleton for a settings section card (title + several input rows).
class SettingsSectionSkeleton extends StatelessWidget {
  final double height;

  const SettingsSectionSkeleton({super.key, this.height = 148});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurface,
        border: Border.all(color: kBorder, width: 1),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBar(widthFactor: 0.4, height: 12),
          const SizedBox(height: 12),
          Expanded(
            child: Column(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(height: 9),
                  const Expanded(child: SkeletonBox(height: 34, radius: kRadiusSm)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
