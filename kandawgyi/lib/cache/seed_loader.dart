import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/models.dart';

/// Bundled offline seed data container for first-launch offline availability (NFR-02).
class SeedBundle {
  const SeedBundle({required this.zones, required this.plants});

  final List<ZoneModel> zones;
  final List<PlantModel> plants;
}

/// Loads initial botanical dataset bundled in `assets/data/seed_data.json`.
class SeedLoader {
  SeedLoader({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const String defaultAssetPath = 'assets/data/seed_data.json';

  final AssetBundle _bundle;

  Future<SeedBundle?> load({String assetPath = defaultAssetPath}) async {
    try {
      final raw = await _bundle.loadString(assetPath);
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;

      final zones = <ZoneModel>[];
      final rawZones = decoded['zones'];
      if (rawZones is List) {
        for (final item in rawZones) {
          if (item is Map) {
            zones.add(ZoneModel.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      zones.sort((a, b) => a.order.compareTo(b.order));

      final plants = <PlantModel>[];
      final rawPlants = decoded['plants'];
      if (rawPlants is List) {
        for (final item in rawPlants) {
          if (item is Map) {
            final plant = PlantModel.fromJson(Map<String, dynamic>.from(item));
            if (!plant.isDeleted) plants.add(plant);
          }
        }
      }
      plants.sort((a, b) => a.nameEn.compareTo(b.nameEn));

      if (zones.isEmpty && plants.isEmpty) return null;
      return SeedBundle(zones: zones, plants: plants);
    } catch (_) {
      return null;
    }
  }
}
