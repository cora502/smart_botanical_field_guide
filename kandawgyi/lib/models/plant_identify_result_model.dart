import 'plant_model.dart';

/// Response model for `POST /api/v1/identify`.
class PlantIdentifyResultModel {
  const PlantIdentifyResultModel({
    required this.recognized,
    required this.confidence,
    required this.message,
    this.plant,
  });

  final bool recognized;
  final double confidence;
  final String message;
  final PlantModel? plant;

  factory PlantIdentifyResultModel.fromJson(Map<String, dynamic> json) {
    final rawPlant = json['plant'];
    return PlantIdentifyResultModel(
      recognized: json['recognized'] == true,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      message: (json['message'] ?? '').toString(),
      plant: rawPlant is Map
          ? PlantModel.fromJson(Map<String, dynamic>.from(rawPlant))
          : null,
    );
  }
}
