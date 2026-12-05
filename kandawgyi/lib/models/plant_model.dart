import 'hotspot_model.dart';

/// အပင်တစ်မျိုးစိတ်၏ ရုက္ခဗေဒဒေတာ မော်ဒယ်။
/// API JSON နှင့် Offline Cache JSON နှစ်မျိုးလုံးအတွက် အသုံးပြုသည်။
class PlantModel {
  const PlantModel({
    required this.id,
    required this.plantId,
    required this.qrCode,
    required this.nameMy,
    required this.nameEn,
    required this.scientificName,
    required this.family,
    this.familyMy = '',
    required this.zoneId,
    this.zoneNameMy = '',
    this.zoneNameEn = '',
    this.descriptionMy = '',
    this.descriptionEn = '',
    this.medicinalUsesMy = '',
    this.medicinalUsesEn = '',
    this.ecologicalUsesMy = '',
    this.ecologicalUsesEn = '',
    this.imageUrl,
    this.modelUrl = '',
    this.modelSizeMb = 0,
    this.hotspots = const [],
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String id;
  final String plantId;
  final String qrCode;
  final String nameMy;
  final String nameEn;
  final String scientificName;
  final String family;
  final String familyMy;
  final String zoneId;
  final String zoneNameMy;
  final String zoneNameEn;
  final String descriptionMy;
  final String descriptionEn;
  final String medicinalUsesMy;
  final String medicinalUsesEn;
  final String ecologicalUsesMy;
  final String ecologicalUsesEn;
  final String? imageUrl;
  final String modelUrl;
  final double modelSizeMb;
  final List<HotspotModel> hotspots;
  final DateTime updatedAt;
  final bool isDeleted;

  factory PlantModel.fromJson(Map<String, dynamic> json) {
    final rawHotspots = json['hotspots'];
    final hotspots = <HotspotModel>[];
    if (rawHotspots is List) {
      for (final item in rawHotspots) {
        if (item is Map) {
          hotspots.add(HotspotModel.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    hotspots.sort((a, b) => a.order.compareTo(b.order));

    return PlantModel(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      plantId: (json['plant_id'] ?? '').toString(),
      qrCode: (json['qr_code'] ?? json['plant_id'] ?? '').toString(),
      nameMy: (json['name_my'] ?? '').toString(),
      nameEn: (json['name_en'] ?? '').toString(),
      scientificName: (json['scientific_name'] ?? '').toString(),
      family: (json['family'] ?? '').toString(),
      familyMy: (json['family_my'] ?? '').toString(),
      zoneId: (json['zone_id'] ?? '').toString(),
      zoneNameMy: (json['zone_name_my'] ?? '').toString(),
      zoneNameEn: (json['zone_name_en'] ?? '').toString(),
      descriptionMy: (json['description_my'] ?? '').toString(),
      descriptionEn: (json['description_en'] ?? '').toString(),
      medicinalUsesMy: (json['medicinal_uses_my'] ?? '').toString(),
      medicinalUsesEn: (json['medicinal_uses_en'] ?? '').toString(),
      ecologicalUsesMy: (json['ecological_uses_my'] ?? '').toString(),
      ecologicalUsesEn: (json['ecological_uses_en'] ?? '').toString(),
      imageUrl: json['image_url']?.toString(),
      modelUrl: (json['model_url'] ?? '').toString(),
      modelSizeMb: _toDouble(json['model_size_mb'], 0),
      hotspots: hotspots,
      updatedAt: _parseDate(json['updated_at']),
      isDeleted: json['is_deleted'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'plant_id': plantId,
    'qr_code': qrCode,
    'name_my': nameMy,
    'name_en': nameEn,
    'scientific_name': scientificName,
    'family': family,
    'family_my': familyMy,
    'zone_id': zoneId,
    'zone_name_my': zoneNameMy,
    'zone_name_en': zoneNameEn,
    'description_my': descriptionMy,
    'description_en': descriptionEn,
    'medicinal_uses_my': medicinalUsesMy,
    'medicinal_uses_en': medicinalUsesEn,
    'ecological_uses_my': ecologicalUsesMy,
    'ecological_uses_en': ecologicalUsesEn,
    'image_url': imageUrl,
    'model_url': modelUrl,
    'model_size_mb': modelSizeMb,
    'hotspots': hotspots.map((item) => item.toJson()).toList(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_deleted': isDeleted,
  };

  String name(bool isMyanmar) => isMyanmar ? nameMy : nameEn;
  String familyName(bool isMyanmar) =>
      isMyanmar && familyMy.isNotEmpty ? familyMy : family;
  String zoneName(bool isMyanmar) => isMyanmar ? zoneNameMy : zoneNameEn;
  String description(bool isMyanmar) =>
      isMyanmar ? descriptionMy : descriptionEn;
  String medicinalUses(bool isMyanmar) =>
      isMyanmar ? medicinalUsesMy : medicinalUsesEn;
  String ecologicalUses(bool isMyanmar) =>
      isMyanmar ? ecologicalUsesMy : ecologicalUsesEn;

  /// 3D ဖိုင်၏ အမည်ကိုသာ ပြန်ပေးသည်။ ဥပမာ `/static/models/orchid.glb` → `orchid.glb`
  String get modelFileName {
    final cleaned = modelUrl.split('?').first;
    final parts = cleaned.split('/');
    return parts.isEmpty ? '' : parts.last;
  }

  /// Offline/Remote ရှာဖွေမှုအတွက် စာသားအားလုံးကို ပေါင်းထားသည်။
  String get searchableText => [
    nameMy,
    nameEn,
    scientificName,
    family,
    familyMy,
    zoneNameMy,
    zoneNameEn,
    plantId,
    qrCode,
  ].join(' ').toLowerCase();

  /// အသုံးပြုသူ ရိုက်ထည့်သော စာသားနှင့် ကိုက်ညီမှုရှိ/မရှိ။
  bool matchesQuery(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    return searchableText.contains(normalized);
  }

  PlantModel copyWith({String? modelUrl, String? imageUrl}) {
    return PlantModel(
      id: id,
      plantId: plantId,
      qrCode: qrCode,
      nameMy: nameMy,
      nameEn: nameEn,
      scientificName: scientificName,
      family: family,
      familyMy: familyMy,
      zoneId: zoneId,
      zoneNameMy: zoneNameMy,
      zoneNameEn: zoneNameEn,
      descriptionMy: descriptionMy,
      descriptionEn: descriptionEn,
      medicinalUsesMy: medicinalUsesMy,
      medicinalUsesEn: medicinalUsesEn,
      ecologicalUsesMy: ecologicalUsesMy,
      ecologicalUsesEn: ecologicalUsesEn,
      imageUrl: imageUrl ?? this.imageUrl,
      modelUrl: modelUrl ?? this.modelUrl,
      modelSizeMb: modelSizeMb,
      hotspots: hotspots,
      updatedAt: updatedAt,
      isDeleted: isDeleted,
    );
  }
}

double _toDouble(dynamic value, double fallback) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

DateTime _parseDate(dynamic value) {
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  return (parsed ?? DateTime.now()).toLocal();
}
