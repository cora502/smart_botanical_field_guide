import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../logic/plant/plant_bloc.dart';
import '../../logic/plant/plant_event.dart';
import '../../logic/plant/plant_state.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/plant_card.dart';
import 'plant_detail_screen.dart';

/// အမည်၊ ဇုန်နှင့် မျိုးရင်းအလိုက် ရှာဖွေ/စစ်ထုတ်နိုင်သော စာမျက်နှာ (FR-04)။
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialZoneId, this.initialQuery});

  final String? initialZoneId;
  final String? initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _controller;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery ?? '');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bloc = context.read<PlantBloc>();
      if (bloc.state.isInitial || !bloc.state.hasData) {
        bloc.add(const LoadPlants());
      }
      bloc.add(FilterByZone(widget.initialZoneId ?? ''));
      bloc.add(FilterByFamily(''));
      bloc.add(SearchPlants(widget.initialQuery ?? ''));
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.search),
        actions: [
          IconButton(
            tooltip: strings.clearFilters,
            onPressed: _clearAll,
            icon: const Icon(Icons.filter_alt_off_outlined),
          ),
        ],
      ),
      body: BlocBuilder<PlantBloc, PlantState>(
        builder: (context, state) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    context.read<PlantBloc>().add(SearchPlants(value));
                    setState(() {});
                  },
                  decoration: InputDecoration(
                    hintText: strings.searchHint,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _controller.clear();
                              context.read<PlantBloc>().add(
                                const SearchPlants(''),
                              );
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
              ),
              _ZoneFilters(state: state),
              _FamilyFilters(state: state),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${state.visiblePlants.length} ${strings.plants}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (state.isOffline)
                      Row(
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            size: 14,
                            color: AppColors.offline,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            strings.offline,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: AppColors.offline,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Expanded(child: _buildResults(context, state)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildResults(BuildContext context, PlantState state) {
    final strings = context.strings;

    if (state.isLoading && !state.hasData) {
      return const LoadingView();
    }
    if (!state.hasData) {
      return AppEmptyState(
        icon: Icons.search_off_rounded,
        title: strings.noData,
        message: strings.noDataDesc,
        actionLabel: strings.retry,
        onAction: () => context.read<PlantBloc>().add(const LoadPlants()),
      );
    }
    if (state.visiblePlants.isEmpty) {
      return AppEmptyState(
        icon: Icons.search_off_rounded,
        title: strings.noResults,
        message: strings.noResultsDesc,
        actionLabel: strings.clearFilters,
        onAction: _clearAll,
      );
    }

    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      itemCount: state.visiblePlants.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final plant = state.visiblePlants[index];
        return PlantCard(
          plant: plant,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PlantDetailScreen(plant: plant),
              ),
            );
          },
        );
      },
    );
  }

  void _clearAll() {
    _controller.clear();
    final bloc = context.read<PlantBloc>();
    bloc.add(const ClearFilters());
    setState(() {});
  }
}

class _ZoneFilters extends StatelessWidget {
  const _ZoneFilters({required this.state});

  final PlantState state;

  @override
  Widget build(BuildContext context) {
    if (state.zones.isEmpty) return const SizedBox.shrink();
    final strings = context.strings;

    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _FilterChip(
            label: strings.allZones,
            selected: state.zoneId.isEmpty,
            onSelected: () {
              context.read<PlantBloc>().add(const FilterByZone(''));
            },
          ),
          for (final zone in state.zones)
            _FilterChip(
              label: zone.name(strings.isMyanmar),
              selected: state.zoneId == zone.zoneId,
              onSelected: () {
                context.read<PlantBloc>().add(FilterByZone(zone.zoneId));
              },
            ),
        ],
      ),
    );
  }
}

class _FamilyFilters extends StatelessWidget {
  const _FamilyFilters({required this.state});

  final PlantState state;

  @override
  Widget build(BuildContext context) {
    if (state.families.isEmpty) return const SizedBox.shrink();
    final strings = context.strings;

    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _FilterChip(
            label: strings.allFamilies,
            selected: state.selectedFamily.isEmpty,
            onSelected: () {
              context.read<PlantBloc>().add(const FilterByFamily(''));
            },
          ),
          for (final family in state.families)
            _FilterChip(
              label: family,
              selected: state.selectedFamily == family,
              onSelected: () {
                context.read<PlantBloc>().add(FilterByFamily(family));
              },
            ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onSelected(),
        showCheckmark: false,
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(
          color: selected ? Colors.white : AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          fontFamily: 'NotoSans',
          fontFamilyFallback: const ['NotoSansMyanmar'],
        ),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.divider,
        ),
      ),
    );
  }
}
