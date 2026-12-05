import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../models/hotspot_model.dart';
import '../../models/plant_model.dart';
import '../widgets/model_viewer_card.dart';
import '../widgets/qr_code_widget.dart';
import '../widgets/section_card.dart';
import 'search_screen.dart';

/// အပင်တစ်ပင်၏ 3D မော်ဒယ်နှင့် ရုက္ခဗေဒအချက်အလက်များကို
/// ပြသသော အသေးစိတ်စာမျက်နှာ (FR-02, FR-03)။
class PlantDetailScreen extends StatelessWidget {
  const PlantDetailScreen({super.key, required this.plant});

  final PlantModel plant;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final isMyanmar = strings.isMyanmar;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          plant.name(isMyanmar),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          ModelViewerCard(plant: plant),
          const SizedBox(height: 16),
          _IdentityCard(plant: plant),
          const SizedBox(height: 12),
          SectionCard(
            title: strings.description,
            icon: Icons.menu_book_outlined,
            child: _BilingualText(
              primary: plant.description(isMyanmar),
              secondary: plant.description(!isMyanmar),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: strings.medicinalUses,
            icon: Icons.spa_outlined,
            accent: const Color(0xFF2E7D32),
            child: _BilingualText(
              primary: plant.medicinalUses(isMyanmar),
              secondary: plant.medicinalUses(!isMyanmar),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: strings.ecologicalUses,
            icon: Icons.eco_outlined,
            accent: const Color(0xFF0277BD),
            child: _BilingualText(
              primary: plant.ecologicalUses(isMyanmar),
              secondary: plant.ecologicalUses(!isMyanmar),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: strings.hotspots,
            icon: Icons.touch_app_outlined,
            accent: AppColors.accent,
            trailing: Text(
              '${plant.hotspots.length}',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: plant.hotspots.isEmpty
                ? Text(
                    context.tr(
                      'ဤအပင်အတွက် 3D အမှတ်အသား မရှိသေးပါ။',
                      'No 3D hotspots are available for this plant yet.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.hotspotsHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      for (
                        var index = 0;
                        index < plant.hotspots.length;
                        index++
                      )
                        _HotspotTile(
                          number: index + 1,
                          hotspot: plant.hotspots[index],
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: strings.qrCode,
            icon: Icons.qr_code_2_rounded,
            accent: AppColors.textSecondary,
            child: Column(
              children: [
                Center(
                  child: QrCodeWidget(
                    data: plant.qrCode,
                    size: 164,
                    foregroundColor: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: SelectableText(
                          plant.qrCode,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: context.tr('ကူးယူရန်', 'Copy'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: plant.qrCode));
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tr(
                                  'QR Code ကို ကူးယူပြီးပါပြီ။',
                                  'QR code copied.',
                                ),
                              ),
                            ),
                          );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.plant});

  final PlantModel plant;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final isMyanmar = strings.isMyanmar;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B5E20), Color(0xFF3E8E41)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            plant.name(isMyanmar),
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            plant.name(!isMyanmar),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
          ),
          const SizedBox(height: 8),
          Text(
            plant.scientificName,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: const Color(0xFFFFE082),
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoPill(
                icon: Icons.park_outlined,
                label: plant.zoneName(isMyanmar),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SearchScreen(initialZoneId: plant.zoneId),
                    ),
                  );
                },
              ),
              _InfoPill(
                icon: Icons.biotech_outlined,
                label: plant.familyName(isMyanmar),
              ),
              _InfoPill(
                icon: Icons.touch_app_outlined,
                label:
                    '${plant.hotspots.length} ${context.tr('အမှတ်အသား', 'hotspots')}',
              ),
              if (plant.modelSizeMb > 0)
                _InfoPill(
                  icon: Icons.view_in_ar_outlined,
                  label: '${plant.modelSizeMb.toStringAsFixed(2)} MB',
                ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: Colors.white.withValues(alpha: 0.2), height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _Meta(label: strings.myanmarName, value: plant.nameMy),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Meta(label: strings.englishName, value: plant.nameEn),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Meta(
                  label: strings.scientificName,
                  value: plant.scientificName,
                  italic: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Meta(
                  label: strings.family,
                  value: plant.familyName(isMyanmar),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetadataLabel extends StatelessWidget {
  const _MetadataLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: Colors.white.withValues(alpha: 0.65)),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.label, required this.value, this.italic = false});

  final String label;
  final String value;
  final bool italic;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MetadataLabel(label: label),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          ),
        ),
      ],
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: pill,
    );
  }
}

class _BilingualText extends StatelessWidget {
  const _BilingualText({required this.primary, required this.secondary});

  final String primary;
  final String secondary;

  @override
  Widget build(BuildContext context) {
    final primaryText = primary.trim().isEmpty ? '—' : primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(primaryText, style: Theme.of(context).textTheme.bodyMedium),
        if (secondary.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              secondary,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }
}

class _HotspotTile extends StatelessWidget {
  const _HotspotTile({required this.number, required this.hotspot});

  final int number;
  final HotspotModel hotspot;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final isMyanmar = strings.isMyanmar;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => ModelViewerCard.showHotspotSheet(context, hotspot),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hotspot.title(isMyanmar),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      hotspot.title(!isMyanmar),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hotspot.description(isMyanmar),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (hotspot.description(!isMyanmar).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          hotspot.description(!isMyanmar),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
