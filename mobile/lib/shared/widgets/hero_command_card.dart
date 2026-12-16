import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

// Represents a single metric item inside the hero command card.
class HeroMetric {
  const HeroMetric({required this.label, required this.value});

  final String label;
  final String value;
}

// Displays a deep navy-slate hero card with a three-column metric strip.
class HeroCommandCard extends StatelessWidget {
  const HeroCommandCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.metrics,
    this.badge,
  });

  final String title;
  final String subtitle;
  final List<HeroMetric> metrics;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final spacing = context.appSpacing;
    final radii = context.appRadii;

    return Container(
      padding: EdgeInsets.all(spacing.lg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radii.lg),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              if (badge != null) badge!,
            ],
          ),
          SizedBox(height: spacing.xs),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.white70,
                ),
          ),
          SizedBox(height: spacing.lg),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.md,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(radii.md),
            ),
            child: Row(
              children: metrics
                  .map(
                    (metric) => Expanded(
                      child: Column(
                        children: [
                          Text(
                            metric.value,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          SizedBox(height: spacing.xs),
                          Text(
                            metric.label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}
