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

  const NeoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.onTap,
    this.onLongPress,
    this.borderRadius = 18,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: p.surface,
      borderRadius: radius,
      border: Border.all(
        color: borderColor ?? p.cardBorder,
        width: p.isGlass ? 1.1 : 1.0,
      ),
      boxShadow: p.isGlass
          ? [
              BoxShadow(
                color: p.accent.withValues(alpha: 0.08),
                blurRadius: 18,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
