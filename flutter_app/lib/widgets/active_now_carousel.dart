import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';

/// Exact Story Studio horizontal "Active Now" carousel with 48px circular progress rings.
class ActiveNowCarousel extends StatelessWidget {
  final List<DemoDownload> activeItems;
  final ValueChanged<DemoDownload> onItemTap;

  const ActiveNowCarousel({
    super.key,
    required this.activeItems,
    required this.onItemTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final hasActive = activeItems.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasActive) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ACTIVE NOW · ${activeItems.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: p.textSecondary,
                  ),
                ),
                Text(
                  '21.2 MB/s',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.accent,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 136,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: activeItems.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) => _ActiveNowCard(
                item: activeItems[index],
                onTap: () => onItemTap(activeItems[index]),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          child: Text(
            'MEDIA LIBRARY',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              color: p.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _ActiveNowCard extends StatelessWidget {
  final DemoDownload item;
  final VoidCallback onTap;

  const _ActiveNowCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final isHls = item.kind == 'HLS';
    final accentColor = item.status == DownloadStatus.paused
        ? p.textSecondary
        : (isHls ? p.accentSecondary : p.accent);
    final badgeText = item.status == DownloadStatus.paused
        ? 'PAU'
        : (isHls ? 'HLS' : 'DL');
    final percent = (item.progress * 100).round().clamp(0, 100);
    final radius = BorderRadius.circular(NeoRadii.carouselCard);

    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          width: 148,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: accentColor.withValues(alpha: p.isLight ? 0.30 : 0.42),
              width: 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accentColor.withValues(alpha: p.isLight ? 0.12 : 0.18),
                p.surface,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: CustomPaint(
                      painter: _RingPainter(
                        progress: item.progress.clamp(0.0, 1.0),
                        trackColor: p.textPrimary.withValues(alpha: 0.12),
                        accentColor: accentColor,
                      ),
                      child: Center(
                        child: Text(
                          '$percent%',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.speedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color accentColor;

  _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 4.5;
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final arcPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.trackColor != trackColor;
  }
}
