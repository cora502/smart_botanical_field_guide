/// ဥယျာဉ်ဇုန် မော်ဒယ်။
class ZoneModel {
  const ZoneModel({
    required this.id,
    required this.zoneId,
    required this.nameMy,
    required this.nameEn,
    this.descriptionMy = '',
    this.descriptionEn = '',
    this.icon = 'local_florist',
    this.colorHex = '#2E7D32',
    this.order = 0,
    this.mapX = 0.5,
    this.mapY = 0.5,
    this.plantCount = 0,
  });

  final String id;
  final String zoneId;
  final String nameMy;
  final String nameEn;
  final String descriptionMy;
  final String descriptionEn;
  final String icon;
  final String colorHex;
  final int order;
  final double mapX;
  final double mapY;
  final int plantCount;

  factory ZoneModel.fromJson(Map<String, dynamic> json) {
    return ZoneModel(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      zoneId: (json['zone_id'] ?? '').toString(),
      nameMy: (json['name_my'] ?? '').toString(),
      nameEn: (json['name_en'] ?? '').toString(),
      descriptionMy: (json['description_my'] ?? '').toString(),
      descriptionEn: (json['description_en'] ?? '').toString(),
      icon: (json['icon'] ?? 'local_florist').toString(),
      colorHex: (json['color_hex'] ?? '#2E7D32').toString(),
      order: _toInt(json['order'], 0),
      mapX: _toDouble(json['map_x'], 0.5),
      mapY: _toDouble(json['map_y'], 0.5),
      plantCount: _toInt(json['plant_count'], 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'zone_id': zoneId,
    'name_my': nameMy,
    'name_en': nameEn,
    'description_my': descriptionMy,
    'description_en': descriptionEn,
    'icon': icon,
    'color_hex': colorHex,
    'order': order,
    'map_x': mapX,
    'map_y': mapY,
    'plant_count': plantCount,
  };

  String name(bool isMyanmar) => isMyanmar ? nameMy : nameEn;
  String description(bool isMyanmar) =>
      isMyanmar ? descriptionMy : descriptionEn;
}

double _toDouble(dynamic value, double fallback) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

int _toInt(dynamic value, int fallback) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
