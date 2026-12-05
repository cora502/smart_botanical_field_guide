import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// အော့ဖ်လိုင်းအချိန်တွင် အသုံးပြုရန် အပင်နှင့် ဇုန်ဒေတာများကို
/// SharedPreferences တွင် သိမ်းဆည်းပေးသော Local Cache အလွှာ (FR-06)။
class LocalCache {
  LocalCache(this._prefs);

  final SharedPreferences _prefs;

  static const String _plantsKey = 'cache.plants.v1';
  static const String _zonesKey = 'cache.zones.v1';
  static const String _lastSyncKey = 'cache.last_sync.v1';
  static const String _localeKey = 'settings.locale.v1';

  // -------------------------------------------------------------------------
  // အပင်များ
  // -------------------------------------------------------------------------

  List<PlantModel> getPlants() {
    final raw = _prefs.getString(_plantsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final plants = <PlantModel>[];
      for (final item in decoded) {
        if (item is Map) {
          final plant = PlantModel.fromJson(Map<String, dynamic>.from(item));
          if (!plant.isDeleted) plants.add(plant);
        }
      }
      return plants;
    } catch (_) {
      return const [];
    }
  }

  Future<void> savePlants(List<PlantModel> plants) async {
    final payload = plants
        .where((plant) => !plant.isDeleted)
        .map((plant) => plant.toJson())
        .toList();
    await _prefs.setString(_plantsKey, jsonEncode(payload));
  }

  /// Server Sync မှ ရရှိသော အပင်များကို ရှိပြီးသားဒေတာနှင့် ပေါင်းစည်းသည်။
  Future<void> upsertPlants(Iterable<PlantModel> incoming) async {
    final map = <String, PlantModel>{
      for (final plant in getPlants()) plant.plantId: plant,
    };
    for (final plant in incoming) {
      if (plant.isDeleted) {
        map.remove(plant.plantId);
      } else {
        map[plant.plantId] = plant;
      }
    }
    final merged = map.values.toList()
      ..sort((a, b) => a.nameEn.compareTo(b.nameEn));
    await savePlants(merged);
  }

  /// Delta Sync မှ ဖျက်လိုက်သော အပင်များကို Cache မှ ဖယ်ရှားသည်။
  Future<void> removePlantIds(Iterable<String> plantIds) async {
    final removed = plantIds.toSet();
    if (removed.isEmpty) return;
    final remaining = getPlants()
        .where((plant) => !removed.contains(plant.plantId))
        .toList();
    await savePlants(remaining);
  }

  /// ID၊ Plant ID သို့မဟုတ် QR Code ဖြင့် Cache ထဲမှ ရှာသည်။
  PlantModel? findPlant(String idOrQr) {
    final needle = idOrQr.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final plant in getPlants()) {
      if (plant.plantId.toLowerCase() == needle ||
          plant.qrCode.toLowerCase() == needle ||
          plant.id.toLowerCase() == needle) {
        return plant;
      }
    }
    return null;
  }

  // -------------------------------------------------------------------------
  // ဇုန်များ
  // -------------------------------------------------------------------------

  List<ZoneModel> getZones() {
    final raw = _prefs.getString(_zonesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final zones = <ZoneModel>[];
      for (final item in decoded) {
        if (item is Map) {
          zones.add(ZoneModel.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      zones.sort((a, b) => a.order.compareTo(b.order));
      return zones;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveZones(List<ZoneModel> zones) async {
    final payload = zones.map((zone) => zone.toJson()).toList();
    await _prefs.setString(_zonesKey, jsonEncode(payload));
  }

  /// Delta Sync မှ ရရှိသော ဇုန်များကို ရှိပြီးသားဒေတာနှင့် ပေါင်းစည်းသည်။
  Future<void> upsertZones(Iterable<ZoneModel> incoming) async {
    final map = <String, ZoneModel>{
      for (final zone in getZones()) zone.zoneId: zone,
    };
    for (final zone in incoming) {
      map[zone.zoneId] = zone;
    }
    final merged = map.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    await saveZones(merged);
  }

  // -------------------------------------------------------------------------
  // Sync အချိန်နှင့် ဆက်တင်များ
  // -------------------------------------------------------------------------

  DateTime? getLastSync() {
    final raw = _prefs.getString(_lastSyncKey);
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  Future<void> saveLastSync(DateTime time) async {
    await _prefs.setString(_lastSyncKey, time.toUtc().toIso8601String());
  }

  String? get localeCode => _prefs.getString(_localeKey);

  Future<void> saveLocaleCode(String code) async {
    await _prefs.setString(_localeKey, code);
  }

  /// အော့ဖ်လိုင်းအသုံးပြုနိုင်ရန် ဒေတာ ရှိ/မရှိ။
  bool get hasPlantData => getPlants().isNotEmpty;
}
