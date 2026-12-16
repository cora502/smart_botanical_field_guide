import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../models/plant_model.dart';

/// အပင်စာရင်းနှင့် ရှာဖွေမှုရလဒ်များတွင် ပြသသော အပင်ကတ်။
class PlantCard extends StatelessWidget {
  const PlantCard({super.key, required this.plant, required this.onTap});

  final PlantModel plant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PlantAvatar(plant: plant),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plant.name(strings.isMyanmar),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      plant.name(strings.isMyanmar == false),
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      plant.scientificName,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: AppColors.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MiniTag(
                          icon: Icons.park_outlined,
                          label: plant.zoneName(strings.isMyanmar),
                          color: AppColors.secondary,
                        ),
                        _MiniTag(
                          icon: Icons.biotech_outlined,
                          label: plant.familyName(strings.isMyanmar),
                          color: AppColors.textSecondary,
                        ),
                        if (plant.hotspots.isNotEmpty)
                          _MiniTag(
                            icon: Icons.touch_app_outlined,
                            label:
                                '${plant.hotspots.length} ${context.tr('အမှတ်အသား', 'hotspots')}',
                            color: AppColors.accent,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  const Icon(
                    Icons.view_in_ar_rounded,
                    color: AppColors.primary,
                    size: 22,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '3D',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlantAvatar extends StatelessWidget {
  const _PlantAvatar({required this.plant});

  final PlantModel plant;

  @override
  Widget build(BuildContext context) {
    final color = switch (plant.zoneId) {
      'orchid' => const Color(0xFF8E44AD),
      'rose' => const Color(0xFFD81B60),
      'medicinal' => const Color(0xFF2E7D32),
      'water' => const Color(0xFF0277BD),
      'cherry_zone' => const Color(0xFFEC407A),
      _ => AppColors.primary,
    };

    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        switch (plant.zoneId) {
          'orchid' => Icons.local_florist_rounded,
          'rose' => Icons.filter_vintage_rounded,
          'medicinal' => Icons.spa_rounded,
          'water' => Icons.water_rounded,
          'cherry_zone' => Icons.yard_rounded,
          _ => Icons.eco_rounded,
        },
        color: color,
        size: 28,
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
