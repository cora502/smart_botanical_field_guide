import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../logic/plant/plant_bloc.dart';
import '../../logic/plant/plant_event.dart';
import '../../logic/plant/plant_state.dart';
import '../../logic/sync/sync_cubit.dart';
import '../../models/zone_model.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/connectivity_banner.dart';
import '../widgets/zone_card.dart';
import 'search_screen.dart';

/// ကန်တော်ကြီးဥယျာဉ်အတွင်းရှိ ဇုန်များနှင့် ဇုန်အလိုက် အပင်များကို
/// လမ်းညွှန်ပြသသော စာမျက်နှာ (FR-05)။
class ZoneMapScreen extends StatefulWidget {
  const ZoneMapScreen({super.key});

  @override
  State<ZoneMapScreen> createState() => _ZoneMapScreenState();
}

class _ZoneMapScreenState extends State<ZoneMapScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bloc = context.read<PlantBloc>();
      if (bloc.state.isInitial || !bloc.state.hasData) {
        bloc.add(const LoadPlants());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.zones),
        actions: [
          IconButton(
            tooltip: strings.sync,
            onPressed: () {
              context.read<SyncCubit>().sync();
            },
            icon: const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: BlocBuilder<PlantBloc, PlantState>(
        builder: (context, state) {
          final isSyncing = context.watch<SyncCubit>().state.isSyncing;
          if (state.isLoading && !state.hasData) {
            return const LoadingView();
          }
          if (state.zones.isEmpty) {
            return AppEmptyState(
              icon: Icons.map_outlined,
              title: strings.noData,
              message: strings.noDataDesc,
              actionLabel: strings.retry,
              onAction: () => context.read<PlantBloc>().add(const LoadPlants()),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              ConnectivityBanner(
                isOffline: state.isOffline,
                isSyncing: isSyncing,
              ),
              Text(
                strings.zoneMapHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              _GardenMap(
                zones: state.zones,
                onZoneTap: (zone) => _showZoneSheet(context, zone),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.zonePlantList,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    '${state.zones.length} ${context.tr('ဇုန်', 'zones')}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final zone in state.zones)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ZoneCard(
                    zone: zone,
                    onTap: () => _openZone(context, zone),
                  ),
                ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        strings.gardenDescription,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openZone(BuildContext context, ZoneModel zone) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchScreen(initialZoneId: zone.zoneId),
      ),
    );
  }

  void _showZoneSheet(BuildContext context, ZoneModel zone) {
    final strings = context.strings;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (context) {
        final color = AppColors.fromHex(zone.colorHex);
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 2, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(zoneIcon(zone.icon), color: color, size: 28),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          zone.name(strings.isMyanmar),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          zone.name(strings.isMyanmar == false),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Text(
                        '${zone.plantCount}',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(color: color),
                      ),
                      Text(
                        context.tr('မျိုးစိတ်', 'species'),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                zone.description(strings.isMyanmar),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (zone.description(strings.isMyanmar == false).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    zone.description(strings.isMyanmar == false),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _openZone(context, zone);
                  },
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text(strings.viewPlants),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GardenMap extends StatelessWidget {
  const _GardenMap({required this.zones, required this.onZoneTap});

  final List<ZoneModel> zones;
  final ValueChanged<ZoneModel> onZoneTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 250,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: _GardenMapPainter()),
              ),
              Positioned(
                top: 12,
                right: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.explore_outlined,
                        size: 13,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        context.tr('ဥယျာဉ်မြေပုံ', 'Garden map'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              for (final zone in zones)
                Positioned(
                  left: (zone.mapX * constraints.maxWidth - 27).clamp(
                    6.0,
                    constraints.maxWidth - 54,
                  ),
                  top: (zone.mapY * constraints.maxHeight - 34).clamp(
                    40.0,
                    constraints.maxHeight - 60,
                  ),
                  child: _ZoneMarker(zone: zone, onTap: () => onZoneTap(zone)),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ZoneMarker extends StatelessWidget {
  const _ZoneMarker({required this.zone, required this.onTap});

  final ZoneModel zone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.fromHex(zone.colorHex);
    final strings = context.strings;

    return Tooltip(
      message: '${zone.name(strings.isMyanmar)} (${zone.plantCount})',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(zoneIcon(zone.icon), color: Colors.white, size: 23),
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                zone.name(strings.isMyanmar),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 9,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GardenMapPainter extends CustomPainter {
  const _GardenMapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFDCECCF), Color(0xFFBFDDAF)],
      ).createShader(rect);
    canvas.drawRect(rect, background);

    // ရေကန်
    final lake = Paint()..color = const Color(0xFF9CCFE8);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.74, size.height * 0.72),
        width: size.width * 0.42,
        height: size.height * 0.38,
      ),
      lake,
    );
    final lakeHighlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.74, size.height * 0.72),
        width: size.width * 0.30,
        height: size.height * 0.22,
      ),
      lakeHighlight,
    );

    // လမ်းကြောင်းများ
    final pathPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(size.width * 0.08, size.height * 0.86)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.62,
        size.width * 0.40,
        size.height * 0.55,
        size.width * 0.52,
        size.height * 0.48,
      )
      ..cubicTo(
        size.width * 0.68,
        size.height * 0.38,
        size.width * 0.78,
        size.height * 0.34,
        size.width * 0.92,
        size.height * 0.12,
      );
    canvas.drawPath(path, pathPaint);

    final pathEdge = Paint()
      ..color = const Color(0xFF8FAE7B).withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawPath(path, pathEdge);

    // သစ်ပင်အစက်များ
    final treePaint = Paint()..color = const Color(0xFF5B9B4A);
    final treeLight = Paint()..color = const Color(0xFF7DB96A);
    for (final point in const [
      Offset(0.12, 0.20),
      Offset(0.18, 0.36),
      Offset(0.34, 0.14),
      Offset(0.48, 0.70),
      Offset(0.56, 0.86),
      Offset(0.88, 0.48),
      Offset(0.90, 0.72),
      Offset(0.38, 0.86),
    ]) {
      final center = Offset(point.dx * size.width, point.dy * size.height);
      canvas.drawCircle(center, 7, treePaint);
      canvas.drawCircle(center.translate(-2.5, -2.5), 3, treeLight);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
