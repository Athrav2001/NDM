import 'dart:ui';

import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';

class NeoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double borderRadius;
  final Color? borderColor;
  final Gradient? gradient;

  const NeoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.onTap,
    this.onLongPress,
    this.borderRadius = NeoRadii.card,
    this.borderColor,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: gradient == null ? p.surface : null,
      gradient: gradient,
      borderRadius: radius,
      border: Border.all(
        color: borderColor ?? p.cardBorder,
        width: 1.0,
      ),
      boxShadow: p.isGlass
          ? [
              BoxShadow(
                color: p.accent.withValues(alpha: 0.09),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ]
          : null,
    );

    Widget body = Container(
      padding: padding,
      decoration: decoration,
      child: child,
    );

    if (p.isGlass) {
      body = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: body,
        ),
      );
    }

    if (onTap != null || onLongPress != null) {
      body = Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: body,
        ),
      );
    }

    if (margin != null) {
      return Padding(padding: margin!, child: body);
    }
    return body;
  }
}

class NeoBadge extends StatelessWidget {
  final String label;
  final Color color;
  final Color? background;

  const NeoBadge({
    super.key,
    required this.label,
    required this.color,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(NeoRadii.badge),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
