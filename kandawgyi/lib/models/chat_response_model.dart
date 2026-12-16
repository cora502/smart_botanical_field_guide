/// AI Botanical Tour Guide (RAG) မှ ပြန်ပေးသော အပင်အညွှန်း။
class ChatSourceModel {
  const ChatSourceModel({
    required this.plantId,
    required this.nameEn,
    required this.nameMy,
    this.score = 0.0,
  });

  final String plantId;
  final String nameEn;
  final String nameMy;
  final double score;

  factory ChatSourceModel.fromJson(Map<String, dynamic> json) {
    final rawScore = json['score'];
    return ChatSourceModel(
      plantId: (json['plant_id'] ?? '').toString(),
      nameEn: (json['name_en'] ?? '').toString(),
      nameMy: (json['name_my'] ?? '').toString(),
      score: rawScore is num ? rawScore.toDouble() : 0.0,
    );
  }

  String name(bool isMyanmar) =>
      isMyanmar && nameMy.isNotEmpty ? nameMy : nameEn;
}

/// `POST /api/v1/chat` မှ ပြန်ပေးသော AI Botanical Tour Guide အဖြေ။
class ChatResponseModel {
  const ChatResponseModel({
    required this.answer,
    this.sources = const [],
    this.zoneId,
    this.zoneNameEn,
    this.zoneNameMy,
  });

  final String answer;
  final List<ChatSourceModel> sources;
  final String? zoneId;
  final String? zoneNameEn;
  final String? zoneNameMy;

  factory ChatResponseModel.fromJson(Map<String, dynamic> json) {
    final rawSources = json['sources'];
    final sources = <ChatSourceModel>[];
    if (rawSources is List) {
      for (final item in rawSources) {
        if (item is Map) {
          sources.add(
            ChatSourceModel.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return ChatResponseModel(
      answer: (json['answer'] ?? '').toString(),
      sources: sources,
      zoneId: json['zone_id']?.toString(),
      zoneNameEn: json['zone_name_en']?.toString(),
      zoneNameMy: json['zone_name_my']?.toString(),
    );
  }
}
