import 'plant_model.dart';
import 'zone_model.dart';

/// `/api/v1/sync` မှ ရရှိသော Delta Sync ရလဒ်။
class SyncResultModel {
  const SyncResultModel({
    required this.serverTime,
    required this.fullSync,
    required this.plants,
    required this.zones,
    required this.deletedPlantIds,
    required this.totalChanges,
  });

  final DateTime serverTime;
  final bool fullSync;
  final List<PlantModel> plants;
  final List<ZoneModel> zones;
  final List<String> deletedPlantIds;
  final int totalChanges;

  factory SyncResultModel.fromJson(Map<String, dynamic> json) {
    final plants = <PlantModel>[];
    final rawPlants = json['plants'];
    if (rawPlants is List) {
      for (final item in rawPlants) {
        if (item is Map) {
          plants.add(PlantModel.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final zones = <ZoneModel>[];
    final rawZones = json['zones'];
    if (rawZones is List) {
      for (final item in rawZones) {
        if (item is Map) {
          zones.add(ZoneModel.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final deleted = <String>[];
    final rawDeleted = json['deleted_plant_ids'];
    if (rawDeleted is List) {
      for (final item in rawDeleted) {
        deleted.add(item.toString());
      }
    }

    return SyncResultModel(
      serverTime:
          DateTime.tryParse(json['server_time']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      fullSync: json['full_sync'] == true,
      plants: plants,
      zones: zones,
      deletedPlantIds: deleted,
      totalChanges: _toInt(json['total_changes'], plants.length),
    );
  }

  bool get hasChanges => totalChanges > 0;
}

int _toInt(dynamic value, int fallback) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
