import 'package:flutter/foundation.dart';

import '../../models/models.dart';

/// အပင်စာရင်း၏ အခြေခံအခြေအနေ။
enum PlantStatus { initial, loading, loaded, failure }

/// အပင်စာရင်း၊ ရှာဖွေမှု၊ Filter နှင့် Detail အတွက် State။
@immutable
class PlantState {
  const PlantState({
    this.status = PlantStatus.initial,
    this.allPlants = const [],
    this.zones = const [],
    this.query = '',
    this.zoneId = '',
    this.selectedFamily = '',
    this.isOffline = false,
    this.isRefreshing = false,
    this.isDetailLoading = false,
    this.lastSync,
    this.errorMy,
    this.errorEn,
    this.detailErrorMy,
    this.detailErrorEn,
    this.selectedPlant,
  });

  final PlantStatus status;
  final List<PlantModel> allPlants;
  final List<ZoneModel> zones;
  final String query;
  final String zoneId;
  final String selectedFamily;
  final bool isOffline;
  final bool isRefreshing;
  final bool isDetailLoading;
  final DateTime? lastSync;
  final String? errorMy;
  final String? errorEn;
  final String? detailErrorMy;
  final String? detailErrorEn;
  final PlantModel? selectedPlant;

  bool get hasData => allPlants.isNotEmpty;
  bool get isInitial => status == PlantStatus.initial;
  bool get isLoading => status == PlantStatus.loading;
  bool get hasError => errorMy != null || errorEn != null;
  bool get hasDetailError => detailErrorMy != null || detailErrorEn != null;

  static const List<String> _preferredFeaturedIds = [
    'rose_02',
    'cherry_01',
    'orchid_03',
    'water_02',
  ];

  /// ပင်မစာမျက်နှာတွင် ပြသရန် အထူးရွေးချယ်ထားသော အပင် ၄ မျိုး။
  /// ရှာဖွေမှု Filter များ၏ သက်ရောက်မှု မရှိစေရန် သီးခြား တွက်ချက်သည်။
  List<PlantModel> get featuredPlants {
    if (allPlants.isEmpty) return const [];
    final byId = <String, PlantModel>{
      for (final plant in allPlants) plant.plantId: plant,
    };
    final picked = <PlantModel>[];
    final seenZones = <String>{};

    for (final id in _preferredFeaturedIds) {
      final plant = byId[id];
      if (plant != null && seenZones.add(plant.zoneId)) {
        picked.add(plant);
        if (picked.length == 4) return picked;
      }
    }

    final sorted = List<PlantModel>.from(allPlants)
      ..sort((a, b) => a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase()));
    for (final plant in sorted) {
      if (plant.plantId == 'med_03') continue;
      if (seenZones.add(plant.zoneId)) {
        picked.add(plant);
        if (picked.length == 4) return picked;
      }
    }
    for (final plant in sorted) {
      if (!picked.contains(plant)) {
        picked.add(plant);
        if (picked.length == 4) break;
      }
    }
    return picked;
  }

  /// ရှာဖွေမှုနှင့် Filter ကို အသုံးပြုပြီး ပြသရမည့် အပင်များ။
  List<PlantModel> get visiblePlants {
    final filtered = allPlants.where((plant) {
      if (zoneId.isNotEmpty && plant.zoneId != zoneId) return false;
      if (selectedFamily.isNotEmpty &&
          plant.family.toLowerCase() != selectedFamily.toLowerCase()) {
        return false;
      }
      return plant.matchesQuery(query);
    }).toList();

    filtered.sort(
      (a, b) => a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase()),
    );
    return filtered;
  }

  /// ရနိုင်သော မျိုးရင်းများ (Filter Chip များအတွက်)။
  List<String> get families {
    final values = allPlants.map((plant) => plant.family).toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return values;
  }

  /// ရွေးထားသော ဇုန်အမည်ကို ပြန်ပေးသည်။
  ZoneModel? get selectedZone {
    if (zoneId.isEmpty) return null;
    for (final zone in zones) {
      if (zone.zoneId == zoneId) return zone;
    }
    return null;
  }

  PlantState copyWith({
    PlantStatus? status,
    List<PlantModel>? allPlants,
    List<ZoneModel>? zones,
    String? query,
    String? zoneId,
    String? selectedFamily,
    bool? isOffline,
    bool? isRefreshing,
    bool? isDetailLoading,
    DateTime? lastSync,
    String? errorMy,
    String? errorEn,
    String? detailErrorMy,
    String? detailErrorEn,
    PlantModel? selectedPlant,
    bool clearError = false,
    bool clearDetailError = false,
    bool clearSelectedPlant = false,
  }) {
    return PlantState(
      status: status ?? this.status,
      allPlants: allPlants ?? this.allPlants,
      zones: zones ?? this.zones,
      query: query ?? this.query,
      zoneId: zoneId ?? this.zoneId,
      selectedFamily: selectedFamily ?? this.selectedFamily,
      isOffline: isOffline ?? this.isOffline,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isDetailLoading: isDetailLoading ?? this.isDetailLoading,
      lastSync: lastSync ?? this.lastSync,
      errorMy: clearError ? null : (errorMy ?? this.errorMy),
      errorEn: clearError ? null : (errorEn ?? this.errorEn),
      detailErrorMy: clearDetailError
          ? null
          : (detailErrorMy ?? this.detailErrorMy),
      detailErrorEn: clearDetailError
          ? null
          : (detailErrorEn ?? this.detailErrorEn),
      selectedPlant: clearSelectedPlant
          ? null
          : (selectedPlant ?? this.selectedPlant),
    );
  }
}
