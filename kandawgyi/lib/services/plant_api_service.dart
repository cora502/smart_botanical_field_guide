import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../constants/api_constants.dart';
import '../models/models.dart';
import 'api_exception.dart';

/// Backend REST API ခေါ်ယူမှုများကို စုစည်းထားသော Service။
class PlantApiService {
  PlantApiService(this._dio);

  final Dio _dio;

  /// အပင်အားလုံးကို Page များအလိုက် ရယူသည်။
  Future<List<PlantModel>> fetchPlants({
    String? query,
    String? zoneId,
    String? family,
    int pageSize = 100,
  }) async {
    return _guard(() async {
      final plants = <PlantModel>[];
      var page = 1;
      var hasMore = true;

      while (hasMore) {
        final response = await _dio.get<Map<String, dynamic>>(
          ApiConstants.plants,
          queryParameters: {
            if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
            if (zoneId != null && zoneId.isNotEmpty) 'zone_id': zoneId,
            if (family != null && family.isNotEmpty) 'family': family,
            'page': page,
            'page_size': pageSize,
          },
        );
        final data = response.data ?? const <String, dynamic>{};
        final items = data['items'];
        if (items is List) {
          for (final item in items) {
            if (item is Map) {
              plants.add(PlantModel.fromJson(Map<String, dynamic>.from(item)));
            }
          }
        }
        hasMore = data['has_more'] == true;
        page += 1;
        // အလွန်များသော Page များဖြင့် အဆုံးမဲ့ Loop မဖြစ်စေရန်။
        if (page > 100) break;
      }

      return plants;
    });
  }

  /// အပင် ID ဖြင့် အသေးစိတ် ရယူသည်။
  Future<PlantModel> fetchPlantById(String plantId) async {
    return _guard(() async {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiConstants.plantById(plantId),
      );
      return PlantModel.fromJson(response.data ?? const {});
    });
  }

  /// QR Code ဖြင့် အပင်ကို ရှာသည်။
  Future<PlantModel> fetchPlantByQr(String qrCode) async {
    return _guard(() async {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiConstants.plantByQr(qrCode),
      );
      return PlantModel.fromJson(response.data ?? const {});
    });
  }

  /// ဥယျာဉ်ဇုန်များကို ရယူသည်။
  Future<List<ZoneModel>> fetchZones() async {
    return _guard(() async {
      final response = await _dio.get<List<dynamic>>(ApiConstants.zones);
      final zones = <ZoneModel>[];
      for (final item in response.data ?? const []) {
        if (item is Map) {
          zones.add(ZoneModel.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      zones.sort((a, b) => a.order.compareTo(b.order));
      return zones;
    });
  }

  /// Delta Sync တောင်းခံသည်။ `lastSync` မပါပါက Full Sync ဖြစ်သည်။
  Future<SyncResultModel> sync({DateTime? lastSync}) async {
    return _guard(() async {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiConstants.sync,
        data: {
          if (lastSync != null) 'last_sync': lastSync.toUtc().toIso8601String(),
          'device_id': 'kandawgyi-mobile',
        },
      );
      return SyncResultModel.fromJson(response.data ?? const {});
    });
  }

  /// Upload a plant photo for AI identification (`POST /api/v1/identify`).
  Future<PlantIdentifyResultModel> identifyPlant(XFile imageFile) async {
    return _guard(() async {
      final bytes = await imageFile.readAsBytes();
      final fileName =
          imageFile.name.isNotEmpty ? imageFile.name : 'plant_photo.jpg';
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: fileName),
      });
      final response = await _dio.post<Map<String, dynamic>>(
        ApiConstants.identify,
        data: formData,
      );
      return PlantIdentifyResultModel.fromJson(response.data ?? const {});
    });
  }

  /// Ask the AI Botanical Tour Guide (`POST /api/v1/chat`).
  Future<ChatResponseModel> askBotanicalGuide(String question) async {
    return _guard(() async {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiConstants.chat,
        data: {'question': question.trim()},
        options: Options(receiveTimeout: const Duration(seconds: 35)),
      );
      return ChatResponseModel.fromJson(response.data ?? const {});
    });
  }

  /// API ခေါ်ယူမှုကို အတူတူ Error ကိုင်တွယ်ရန် ကြားခံ Function။
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}
