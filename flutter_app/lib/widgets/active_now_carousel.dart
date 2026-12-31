import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';

class ActiveNowCarousel extends StatelessWidget {
  final List<DemoDownload> activeItems;
  final String totalSpeedLabel;
  final ValueChanged<DemoDownload> onItemTap;
  final ValueChanged<DemoDownload> onTogglePause;

  const ActiveNowCarousel({
    super.key,
    required this.activeItems,
    required this.totalSpeedLabel,
    required this.onItemTap,
    required this.onTogglePause,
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
                  totalSpeedLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.accentBright,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 176,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: activeItems.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) => _ActiveNowCard(
                item: activeItems[index],
                onTap: () => onItemTap(activeItems[index]),
                onTogglePause: () => onTogglePause(activeItems[index]),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          child: Text(
            'LIBRARY',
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

Color stageColorFor(NeoPalette p, DownloadStatus status) {
  switch (status) {
    case DownloadStatus.downloading:
      return p.statusDownloading;
    case DownloadStatus.audio:
      return p.statusAudio;
    case DownloadStatus.merging:
    case DownloadStatus.retrying:
      return p.statusMerging;
    case DownloadStatus.paused:
    case DownloadStatus.queued:
      return p.statusPaused;
    case DownloadStatus.completed:
      return p.statusCompleted;
    case DownloadStatus.failed:
      return p.statusError;
  }
}

class _ActiveNowCard extends StatelessWidget {
  final DemoDownload item;
  final VoidCallback onTap;
  final VoidCallback onTogglePause;

  const _ActiveNowCard({
    required this.item,
    required this.onTap,
    required this.onTogglePause,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final accentColor = stageColorFor(p, item.status);
    final percent = (item.progress * 100).round().clamp(0, 100);
    final radius = BorderRadius.circular(NeoRadii.carouselCard);

    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          width: 174,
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
                accentColor.withValues(alpha: p.isLight ? 0.12 : 0.16),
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(NeoRadii.badge),
                        ),
                        child: Text(
                          item.stageBadge,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        padding: EdgeInsets.zero,
                        onPressed: onTogglePause,
                        icon: Icon(
                          item.status == DownloadStatus.paused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          color: p.textPrimary,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${item.speedLabel} • ${item.etaLabel}',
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
