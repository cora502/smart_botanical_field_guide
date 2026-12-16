import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../models/zone_model.dart';

/// ဥယျာဉ်ဇုန် တစ်ခုကို ပြသသော ကတ်။
class ZoneCard extends StatelessWidget {
  const ZoneCard({super.key, required this.zone, required this.onTap});

  final ZoneModel zone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.fromHex(zone.colorHex);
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
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(zoneIcon(zone.icon), color: color, size: 27),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      zone.name(strings.isMyanmar),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      zone.name(strings.isMyanmar == false),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      zone.description(strings.isMyanmar),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  Text(
                    '${zone.plantCount}',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(color: color, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    context.tr('မျိုးစိတ်', 'species'),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Backend မှ ပေးသော Icon အမည်ကို Material Icon အဖြစ် ပြောင်းသည်။
IconData zoneIcon(String name) {
  return switch (name) {
    'rose' => Icons.filter_vintage_rounded,
    'spa' => Icons.spa_rounded,
    'water' => Icons.water_rounded,
    'park' => Icons.park_rounded,
    'cherry' => Icons.yard_rounded,
    _ => Icons.local_florist_rounded,
  };
}
