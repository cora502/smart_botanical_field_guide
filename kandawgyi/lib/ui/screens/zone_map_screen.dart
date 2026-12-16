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
  const ZoneMapScreen({super.key, this.initialZoneId});

  final String? initialZoneId;

  @override
  State<ZoneMapScreen> createState() => _ZoneMapScreenState();
}

class _ZoneMapScreenState extends State<ZoneMapScreen> {
  bool _openedInitialZone = false;
  String? _selectedZoneId;

  @override
  void initState() {
    super.initState();
    _selectedZoneId = widget.initialZoneId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bloc = context.read<PlantBloc>();
      if (bloc.state.isInitial || !bloc.state.hasData) {
        bloc.add(const LoadPlants());
      } else {
        _openInitialZoneIfNeeded(bloc.state.zones);
      }
    });
  }

  void _openInitialZoneIfNeeded(List<ZoneModel> zones) {
    if (_openedInitialZone || widget.initialZoneId == null) return;
    for (final zone in zones) {
      if (zone.zoneId == widget.initialZoneId) {
        _openedInitialZone = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _selectAndShowZone(context, zone);
        });
        break;
      }
    }
  }

  void _selectAndShowZone(BuildContext context, ZoneModel zone) {
    setState(() => _selectedZoneId = zone.zoneId);
    _showZoneSheet(context, zone);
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

          _openInitialZoneIfNeeded(state.zones);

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
                selectedZoneId: _selectedZoneId,
                onZoneTap: (zone) => _selectAndShowZone(context, zone),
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
  const _GardenMap({
    required this.zones,
    required this.selectedZoneId,
    required this.onZoneTap,
  });

  final List<ZoneModel> zones;
  final String? selectedZoneId;
  final ValueChanged<ZoneModel> onZoneTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 270,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _GardenMapPainter(
                    zones: zones,
                    selectedZoneId: selectedZoneId,
                  ),
                ),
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
                    color: Colors.white.withValues(alpha: 0.86),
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
              // Lake label
              Positioned(
                left: constraints.maxWidth * 0.72,
                top: constraints.maxHeight * 0.56,
                child: Text(
                  context.tr('ရေကန်', 'Lake'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF01579B).withValues(alpha: 0.7),
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              ),
              // Entrance marker at bottom-left start of main pathway
              Positioned(
                left: (constraints.maxWidth * 0.08 - 18).clamp(
                  6.0,
                  constraints.maxWidth - 96,
                ),
                top: (constraints.maxHeight * 0.86 - 20).clamp(
                  6.0,
                  constraints.maxHeight - 36,
                ),
                child: _EntranceMarker(
                  label: context.tr('ဝင်ပေါက်', 'Entrance'),
                ),
              ),
              for (final zone in zones)
                Positioned(
                  left: (zone.mapX * constraints.maxWidth - 27).clamp(
                    6.0,
                    constraints.maxWidth - 54,
                  ),
                  top: (zone.mapY * constraints.maxHeight - 34).clamp(
                    32.0,
                    constraints.maxHeight - 62,
                  ),
                  child: _ZoneMarker(
                    zone: zone,
                    isSelected: zone.zoneId == selectedZoneId,
                    onTap: () => onZoneTap(zone),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _EntranceMarker extends StatelessWidget {
  const _EntranceMarker({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.login_rounded, color: Colors.white, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoneMarker extends StatelessWidget {
  const _ZoneMarker({
    required this.zone,
    required this.isSelected,
    required this.onTap,
  });

  final ZoneModel zone;
  final bool isSelected;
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
            Stack(
              alignment: Alignment.center,
              children: [
                if (isSelected) _PulseHalo(color: color),
                Container(
                  width: isSelected ? 50 : 44,
                  height: isSelected ? 50 : 44,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white,
                      width: isSelected ? 3.5 : 2.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: isSelected ? 0.55 : 0.35),
                        blurRadius: isSelected ? 14 : 9,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    zoneIcon(zone.icon),
                    color: Colors.white,
                    size: isSelected ? 25 : 22,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected ? color : Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(6),
                border: isSelected
                    ? Border.all(color: Colors.white, width: 1)
                    : null,
              ),
              child: Text(
                zone.name(strings.isMyanmar),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: isSelected ? Colors.white : AppColors.textPrimary,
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

class _PulseHalo extends StatefulWidget {
  const _PulseHalo({required this.color});

  final Color color;

  @override
  State<_PulseHalo> createState() => _PulseHaloState();
}

class _PulseHaloState extends State<_PulseHalo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        return Container(
          width: 48 + (t * 20),
          height: 48 + (t * 20),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: (1 - t) * 0.4),
          ),
        );
      },
    );
  }
}

class _GardenMapPainter extends CustomPainter {
  const _GardenMapPainter({
    required this.zones,
    required this.selectedZoneId,
  });

  final List<ZoneModel> zones;
  final String? selectedZoneId;

  static const Offset _entrance = Offset(0.08, 0.86);
  static const Offset _junctionLower = Offset(0.32, 0.66);
  static const Offset _junctionCenter = Offset(0.50, 0.48);
  static const Offset _junctionUpper = Offset(0.68, 0.30);

  Offset _branchAnchor(ZoneModel zone) {
    return switch (zone.zoneId) {
      'medicinal' => _junctionLower,
      'cherry_zone' => _junctionCenter,
      'orchid' => _junctionCenter,
      'rose' => _junctionUpper,
      'water' => _junctionCenter,
      _ => _junctionCenter,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE2F1D5), Color(0xFFC2DFAF)],
      ).createShader(rect);
    canvas.drawRect(rect, background);

    // Soft garden lawn / terrain patches
    final lawnPaint = Paint()
      ..color = const Color(0xFFB5D8A0).withValues(alpha: 0.45);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.24, size.height * 0.28),
        width: size.width * 0.34,
        height: size.height * 0.30,
      ),
      lawnPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.72, size.height * 0.24),
        width: size.width * 0.32,
        height: size.height * 0.26,
      ),
      lawnPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.26, size.height * 0.72),
        width: size.width * 0.30,
        height: size.height * 0.26,
      ),
      lawnPaint,
    );

    // Lake / Water Zone
    final lake = Paint()..color = const Color(0xFF98CDE8);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.75, size.height * 0.74),
        width: size.width * 0.42,
        height: size.height * 0.38,
      ),
      lake,
    );
    final lakeHighlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.75, size.height * 0.74),
        width: size.width * 0.30,
        height: size.height * 0.24,
      ),
      lakeHighlight,
    );

    Offset p(Offset norm) => Offset(norm.dx * size.width, norm.dy * size.height);

    // Secondary branching footpaths to each zone
    final branchPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    for (final zone in zones) {
      final anchor = _branchAnchor(zone);
      final target = Offset(zone.mapX, zone.mapY);
      if ((anchor - target).distance > 0.03) {
        final branch = Path()
          ..moveTo(p(anchor).dx, p(anchor).dy)
          ..quadraticBezierTo(
            p(Offset((anchor.dx + target.dx) / 2, anchor.dy)).dx,
            p(Offset((anchor.dx + target.dx) / 2, anchor.dy)).dy,
            p(target).dx,
            p(target).dy,
          );
        canvas.drawPath(branch, branchPaint);
      }
    }

    // Main Pathway (Entrance -> Center -> Northeast)
    final pathPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    final mainPath = Path()
      ..moveTo(p(_entrance).dx, p(_entrance).dy)
      ..cubicTo(
        size.width * 0.24,
        size.height * 0.72,
        size.width * 0.38,
        size.height * 0.58,
        p(_junctionCenter).dx,
        p(_junctionCenter).dy,
      )
      ..cubicTo(
        size.width * 0.62,
        size.height * 0.36,
        size.width * 0.76,
        size.height * 0.28,
        size.width * 0.92,
        size.height * 0.12,
      );
    canvas.drawPath(mainPath, pathPaint);

    final pathEdge = Paint()
      ..color = const Color(0xFF8FAE7B).withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(mainPath, pathEdge);

    // Highlighted route from Entrance to selected zone
    if (selectedZoneId != null) {
      ZoneModel? targetZone;
      for (final z in zones) {
        if (z.zoneId == selectedZoneId) {
          targetZone = z;
          break;
        }
      }
      if (targetZone != null) {
        final routeColor = AppColors.fromHex(targetZone.colorHex);
        final routePath = Path()..moveTo(p(_entrance).dx, p(_entrance).dy);
        final target = Offset(targetZone.mapX, targetZone.mapY);

        if (targetZone.zoneId == 'medicinal') {
          routePath.lineTo(p(_junctionLower).dx, p(_junctionLower).dy);
        } else if (targetZone.zoneId == 'rose') {
          routePath
            ..lineTo(p(_junctionCenter).dx, p(_junctionCenter).dy)
            ..lineTo(p(_junctionUpper).dx, p(_junctionUpper).dy);
        } else {
          routePath.lineTo(p(_junctionCenter).dx, p(_junctionCenter).dy);
        }
        routePath.lineTo(p(target).dx, p(target).dy);

        final glowPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        final highlightPaint = Paint()
          ..color = routeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(routePath, glowPaint);
        canvas.drawPath(routePath, highlightPaint);
      }
    }

    // Tree accents
    final treePaint = Paint()..color = const Color(0xFF5B9B4A);
    final treeLight = Paint()..color = const Color(0xFF7DB96A);
    for (final point in const [
      Offset(0.12, 0.20),
      Offset(0.16, 0.42),
      Offset(0.36, 0.14),
      Offset(0.46, 0.76),
      Offset(0.56, 0.88),
      Offset(0.88, 0.46),
      Offset(0.92, 0.72),
      Offset(0.38, 0.88),
    ]) {
      final center = p(point);
      canvas.drawCircle(center, 7, treePaint);
      canvas.drawCircle(center.translate(-2.5, -2.5), 3, treeLight);
    }
  }

  @override
  bool shouldRepaint(covariant _GardenMapPainter oldDelegate) =>
      oldDelegate.selectedZoneId != selectedZoneId ||
      oldDelegate.zones.length != zones.length;
}
