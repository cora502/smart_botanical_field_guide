import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../logic/locale/locale_cubit.dart';
import '../../logic/plant/plant_bloc.dart';
import '../../logic/plant/plant_event.dart';
import '../../logic/plant/plant_state.dart';
import '../../logic/sync/sync_cubit.dart';
import '../../logic/sync/sync_state.dart';
import '../../models/plant_model.dart';
import '../../repositories/plant_repository.dart';
import '../widgets/ai_identify_helper.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/connectivity_banner.dart';
import '../widgets/plant_card.dart';
import '../widgets/section_card.dart';
import 'chat_screen.dart';
import 'plant_detail_screen.dart';
import 'qr_scanner_screen.dart';
import 'search_screen.dart';
import 'zone_map_screen.dart';

/// အက်ပလီကေးရှင်း၏ ပင်မစာမျက်နှာ။
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PlantBloc>().add(const LoadPlants());
      _syncIfOnline();
    });
  }

  Future<void> _syncIfOnline() async {
    final repository = context.read<PlantRepository>();
    final online = await repository.isOnline();
    if (!mounted || !online) return;
    await context.read<SyncCubit>().sync();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openChat(context),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.auto_awesome_rounded),
        label: Text(context.tr('AI လမ်းညွှန်', 'AI Guide')),
      ),
      body: MultiBlocListener(
        listeners: [
          BlocListener<PlantBloc, PlantState>(
            listenWhen: (previous, current) =>
                previous.isOffline && !current.isOffline,
            listener: (context, _) {
              context.read<SyncCubit>().sync();
            },
          ),
          BlocListener<SyncCubit, SyncState>(
            listenWhen: (previous, current) =>
                previous.status != current.status ||
                previous.isOffline != current.isOffline,
            listener: (context, syncState) {
              if (syncState.isSuccess) {
                context.read<PlantBloc>().add(const LoadPlants(silent: true));
                if (syncState.changeCount > 0) {
                  _showSnack(
                    context,
                    context.tr(
                      'အပင်ဒေတာ ${syncState.changeCount} ခု အသစ်ပြောင်းပြီးပါပြီ။',
                      '${syncState.changeCount} updates synced successfully.',
                    ),
                  );
                }
              } else if (syncState.isOffline) {
                if (!context.read<PlantBloc>().state.hasData) {
                  context.read<PlantBloc>().add(const LoadPlants(silent: true));
                }
              } else if (syncState.isFailure &&
                  !context.read<PlantBloc>().state.isOffline) {
                _showSnack(
                  context,
                  context.tr(
                    syncState.errorMy ?? 'Sync မအောင်မြင်ပါ',
                    syncState.errorEn ?? 'Sync failed',
                  ),
                );
              }
            },
          ),
        ],
        child: RefreshIndicator(
          onRefresh: () async {
            await context.read<SyncCubit>().sync();
          },
          child: BlocBuilder<PlantBloc, PlantState>(
            builder: (context, state) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  _GardenHeader(
                    strings: strings,
                    lastSync: state.lastSync,
                    isSyncing: context.watch<SyncCubit>().state.isSyncing,
                    onLanguageTap: () {
                      context.read<LocaleCubit>().toggle();
                    },
                    onSyncTap: () {
                      context.read<SyncCubit>().sync();
                    },
                  ),
                  ConnectivityBanner(
                    isOffline: state.isOffline,
                    isSyncing: context.watch<SyncCubit>().state.isSyncing,
                  ),
                  if (state.isLoading && !state.hasData)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: LoadingView(),
                    )
                  else if (state.status == PlantStatus.failure &&
                      !state.hasData)
                    AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: context.tr('ဒေတာ မရနိုင်ပါ', 'Data unavailable'),
                      message: context.tr(
                        state.errorMy ?? 'အော့ဖ်လိုင်းဒေတာ မရှိသေးပါ။ အင်တာနက်ချိတ်ဆက်ပြီး Sync လုပ်ပါ။',
                        state.errorEn ?? 'No offline data yet. Connect to the internet and sync.',
                      ),
                      actionLabel: strings.retry,
                      onAction: () {
                        context.read<PlantBloc>().add(const LoadPlants());
                        context.read<SyncCubit>().sync();
                      },
                    )
                  else ...[
                    _QuickActions(
                      onScan: () => _openScanner(context),
                      onIdentifyAi: () => startAiPlantIdentify(context),
                      onSearch: () => _openSearch(context),
                      onZones: () => _openZones(context),
                      onSync: () => context.read<SyncCubit>().sync(),
                    ),
                    if (state.hasData) ...[
                      const SizedBox(height: 8),
                      _SectionHeader(
                        title: strings.featured,
                        actionLabel: strings.allPlants,
                        onAction: () => _openSearch(context),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            for (final plant in state.featuredPlants)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: PlantCard(
                                  plant: plant,
                                  onTap: () => _openPlant(context, plant),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SectionCard(
                        title: strings.aboutGarden,
                        icon: Icons.info_outline_rounded,
                        accent: AppColors.secondary,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              strings.gardenDescription,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const Icon(
                                  Icons.place_outlined,
                                  size: 16,
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    strings.locationValue,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _openPlant(BuildContext context, PlantModel plant) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PlantDetailScreen(plant: plant)),
    );
  }

  void _openScanner(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const QrScannerScreen()));
  }

  void _openSearch(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SearchScreen()));
  }

  void _openZones(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ZoneMapScreen()));
  }

  void _openChat(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ChatScreen()));
  }

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _GardenHeader extends StatelessWidget {
  const _GardenHeader({
    required this.strings,
    required this.lastSync,
    required this.isSyncing,
    required this.onLanguageTap,
    required this.onSyncTap,
  });

  final AppStrings strings;
  final DateTime? lastSync;
  final bool isSyncing;
  final VoidCallback onLanguageTap;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF14401A), Color(0xFF2E7D32)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.local_florist_rounded,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.appShortName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        strings.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                _HeaderButton(
                  tooltip: strings.language,
                  icon: Icons.translate_rounded,
                  label: strings.isMyanmar ? 'EN' : 'မြန်',
                  onTap: onLanguageTap,
                ),
                const SizedBox(width: 8),
                _HeaderButton(
                  tooltip: strings.sync,
                  icon: Icons.sync_rounded,
                  onTap: isSyncing ? null : onSyncTap,
                  busy: isSyncing,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              strings.tagline,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white.withValues(alpha: 0.92),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    color: Colors.white70,
                    size: 16,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '${strings.lastSync}: ${_formatTime(lastSync, strings)}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.offline_bolt_outlined,
                    color: Colors.white70,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    strings.offlineMode,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime? time, AppStrings strings) {
    if (time == null) return strings.neverSynced;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.day)}/${two(time.month)}/${time.year} '
        '${two(time.hour)}:${two(time.minute)}';
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.label,
    this.busy = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final String? label;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(icon, size: 18, color: Colors.white),
              if (label != null) ...[
                const SizedBox(width: 4),
                Text(
                  label!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onScan,
    required this.onIdentifyAi,
    required this.onSearch,
    required this.onZones,
    required this.onSync,
  });

  final VoidCallback onScan;
  final VoidCallback onIdentifyAi;
  final VoidCallback onSearch;
  final VoidCallback onZones;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.quickActions,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.75,
            children: [
              _QuickAction(
                icon: Icons.qr_code_scanner_rounded,
                title: strings.scanQr,
                subtitle: strings.tapToView,
                color: AppColors.primary,
                onTap: onScan,
                highlighted: true,
              ),
              _QuickAction(
                icon: Icons.search_rounded,
                title: strings.search,
                subtitle: strings.filterBy,
                color: const Color(0xFF6A1B9A),
                onTap: onSearch,
              ),
              _QuickAction(
                icon: Icons.map_outlined,
                title: strings.zones,
                subtitle: strings.zoneMap,
                color: const Color(0xFF0277BD),
                onTap: onZones,
              ),
              _QuickAction(
                icon: Icons.sync_rounded,
                title: strings.sync,
                subtitle: strings.readyOffline,
                color: AppColors.accent,
                onTap: onSync,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _QuickAction(
            icon: Icons.auto_awesome_rounded,
            title: 'Identify Plant (AI)',
            subtitle: 'Take or upload a plant photo',
            color: const Color(0xFF00897B),
            onTap: onIdentifyAi,
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final background = highlighted ? color : AppColors.surface;
    final foreground = highlighted ? Colors.white : color;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: highlighted ? color : AppColors.divider),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: foreground, size: 22),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: highlighted
                            ? Colors.white
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: highlighted
                            ? Colors.white.withValues(alpha: 0.8)
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
