/// 3D မော်ဒယ်ပေါ်ရှိ အပင်အစိတ်အပိုင်း အမှတ်အသား (Hotspot) မော်ဒယ်။
class HotspotModel {
  const HotspotModel({
    required this.hotspotId,
    required this.titleMy,
    required this.titleEn,
    this.descriptionMy = '',
    this.descriptionEn = '',
    this.positionX = 0.5,
    this.positionY = 0.5,
    this.positionZ = 0,
    this.normalX = 0,
    this.normalY = 1,
    this.normalZ = 0,
    this.order = 0,
  });

  final String hotspotId;
  final String titleMy;
  final String titleEn;
  final String descriptionMy;
  final String descriptionEn;
  final double positionX;
  final double positionY;
  final double positionZ;
  final double normalX;
  final double normalY;
  final double normalZ;
  final int order;

  factory HotspotModel.fromJson(Map<String, dynamic> json) {
    return HotspotModel(
      hotspotId: (json['hotspot_id'] ?? '').toString(),
      titleMy: (json['title_my'] ?? '').toString(),
      titleEn: (json['title_en'] ?? '').toString(),
      descriptionMy: (json['description_my'] ?? '').toString(),
      descriptionEn: (json['description_en'] ?? '').toString(),
      positionX: _toDouble(json['position_x'], 0.5),
      positionY: _toDouble(json['position_y'], 0.5),
      positionZ: _toDouble(json['position_z'], 0),
      normalX: _toDouble(json['normal_x'], 0),
      normalY: _toDouble(json['normal_y'], 1),
      normalZ: _toDouble(json['normal_z'], 0),
      order: _toInt(json['order'], 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'hotspot_id': hotspotId,
    'title_my': titleMy,
    'title_en': titleEn,
    'description_my': descriptionMy,
    'description_en': descriptionEn,
    'position_x': positionX,
    'position_y': positionY,
    'position_z': positionZ,
    'normal_x': normalX,
    'normal_y': normalY,
    'normal_z': normalZ,
    'order': order,
  };

  String title(bool isMyanmar) => isMyanmar ? titleMy : titleEn;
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
