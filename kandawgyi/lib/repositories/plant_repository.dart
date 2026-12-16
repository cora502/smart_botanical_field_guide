import 'dart:async';

import 'package:image_picker/image_picker.dart';

import '../cache/local_cache.dart';
import '../cache/seed_loader.dart';
import '../models/models.dart';
import '../services/api_exception.dart';
import '../services/connectivity_service.dart';
import '../services/model_cache_service.dart';
import '../services/plant_api_service.dart';

/// Offline-First ဒေတာရယူမှုအတွက် Remote API နှင့် Local Cache ကို
/// ပေါင်းကူးပေးသော Repository (FR-06)။
///
/// UI သည် Cache မှ ဒေတာကို ချက်ချင်းရရှိပြီး နောက်ခံတွင်
/// Delta Sync မှတစ်ဆင့် အသစ်ပြောင်းလဲမှုများကို ရယူသည်။
class PlantRepository {
  PlantRepository({
    required this._api,
    required this._cache,
    required this._modelCache,
    required this._connectivity,
    SeedLoader? seedLoader,
  }) : _seedLoader = seedLoader ?? SeedLoader();

  final PlantApiService _api;
  final LocalCache _cache;
  final ModelCacheService _modelCache;
  final ConnectivityService _connectivity;
  final SeedLoader _seedLoader;

  LocalCache get cache => _cache;

  /// အင်တာနက်ရရှိနိုင်မှု။
  Future<bool> isOnline() => _connectivity.isOnline();

  /// ချိတ်ဆက်မှု အခြေအနေ Stream။
  Stream<bool> get connectivityChanges => _connectivity.onStatusChange;

  /// ပထမဆုံး စတင်ချိန်တွင် Cache ဗလာဖြစ်နေပါက Bundled Offline Seed ကို
  /// ကြိုတင်ထည့်သွင်းပေးသည် (NFR-02)။ `lastSync` ကို မသတ်မှတ်ထားသဖြင့်
  /// အွန်လိုင်းရောက်သည့်အခါ Server မှ Full Sync ပြန်လုပ်နိုင်မည်။
  Future<bool> ensureOfflineSeed() async {
    final needsPlants = !_cache.hasPlantData;
    final needsZones = _cache.getZones().isEmpty;
    if (!needsPlants && !needsZones) return false;

    final bundle = await _seedLoader.load();
    if (bundle == null) return false;

    if (needsPlants && bundle.plants.isNotEmpty) {
      await _cache.savePlants(bundle.plants);
    }
    if (needsZones && bundle.zones.isNotEmpty) {
      await _cache.saveZones(bundle.zones);
    }
    return bundle.plants.isNotEmpty || bundle.zones.isNotEmpty;
  }

  /// အပင်စာရင်းကို Offline-First ဖြင့် ရယူသည်။
  ///
  /// Cache တွင် ဒေတာရှိပါက ချက်ချင်းပြန်ပေးသည်။ `forceRefresh` ဖြစ်ပါက
  /// ဆာဗာမှ အသစ်ရယူပြီး Cache ကို Update လုပ်သည်။
  Future<List<PlantModel>> getPlants({bool forceRefresh = false}) async {
    final cached = _cache.getPlants();

    if (!forceRefresh && cached.isNotEmpty) {
      return cached;
    }

    try {
      final remote = await _api.fetchPlants();
      await _cache.savePlants(remote);
      _prefetchModels(remote);
      return remote;
    } on ApiException {
      if (cached.isNotEmpty) return cached;
      if (await ensureOfflineSeed()) {
        final seeded = _cache.getPlants();
        if (seeded.isNotEmpty) return seeded;
      }
      rethrow;
    }
  }

  /// ဇုန်စာရင်းကို Offline-First ဖြင့် ရယူသည်။
  Future<List<ZoneModel>> getZones({bool forceRefresh = false}) async {
    final cached = _cache.getZones();
    if (!forceRefresh && cached.isNotEmpty) return cached;

    try {
      final remote = await _api.fetchZones();
      await _cache.saveZones(remote);
      return remote;
    } on ApiException {
      if (cached.isNotEmpty) return cached;
      if (await ensureOfflineSeed()) {
        final seeded = _cache.getZones();
        if (seeded.isNotEmpty) return seeded;
      }
      rethrow;
    }
  }

  /// အပင်တစ်ခုကို ID ဖြင့် ရယူသည်။ Cache ကို ဦးစားပေးသည်။
  Future<PlantModel> getPlant(
    String plantId, {
    bool forceRefresh = false,
  }) async {
    final cached = _cache.findPlant(plantId);
    if (!forceRefresh && cached != null) return cached;

    try {
      final remote = await _api.fetchPlantById(plantId);
      await _cache.upsertPlants([remote]);
      unawaited(_modelCache.prefetch(remote));
      return remote;
    } on ApiException {
      if (cached != null) return cached;
      if (await ensureOfflineSeed()) {
        final seeded = _cache.findPlant(plantId);
        if (seeded != null) return seeded;
      }
      rethrow;
    }
  }

  /// QR Code ဖြင့် အပင်ကို ရှာသည်။ အော့ဖ်လိုင်းတွင်လည်း Cache မှ ရှာနိုင်သည်။
  Future<PlantModel> getPlantByQr(String qrCode) async {
    final normalized = _normalizeQr(qrCode);
    var cached = _cache.findPlant(normalized);
    if (cached != null) return cached;

    if (!_cache.hasPlantData) {
      await ensureOfflineSeed();
      cached = _cache.findPlant(normalized);
      if (cached != null) return cached;
    }

    if (_cache.hasPlantData && !await isOnline()) {
      throw ApiException(
        messageMy: 'မမှန်ကန်သော အပင် QR Code',
        messageEn: 'Invalid Plant QR Code',
        statusCode: 404,
        isOffline: true,
      );
    }

    final remote = await _api.fetchPlantByQr(normalized);
    await _cache.upsertPlants([remote]);
    unawaited(_modelCache.prefetch(remote));
    return remote;
  }

  /// `/sync` Endpoint ကို ခေါ်ပြီး Cache ကို Update လုပ်သည်။
  Future<SyncResultModel> sync() async {
    final lastSync = _cache.getLastSync();
    final result = await _api.sync(lastSync: lastSync);

    if (result.fullSync) {
      await _cache.savePlants(result.plants);
      await _cache.saveZones(result.zones);
    } else {
      await _cache.upsertPlants(result.plants);
      await _cache.upsertZones(result.zones);
    }

    // Soft delete လုပ်ထားသော အပင်များကို Cache မှ ဖယ်ရှားသည်။
    await _cache.removePlantIds(result.deletedPlantIds);
    await _cache.saveLastSync(result.serverTime);

    _prefetchModels(result.plants);
    return result;
  }

  /// Identify a plant from a photo using the backend AI endpoint.
  Future<PlantIdentifyResultModel> identifyPlant(XFile imageFile) async {
    if (!await isOnline()) {
      throw ApiException(
        messageMy: 'အင်တာနက် ချိတ်ဆက်မှု မရှိပါ။',
        messageEn: 'No internet connection. Please connect to identify plants with AI.',
        isOffline: true,
      );
    }

    final result = await _api.identifyPlant(imageFile);
    if (result.recognized && result.plant != null) {
      await _cache.upsertPlants([result.plant!]);
      unawaited(_modelCache.prefetch(result.plant!));
    }
    return result;
  }

  /// Ask the AI Botanical Tour Guide a question via `POST /api/v1/chat`.
  Future<ChatResponseModel> askBotanicalGuide(String question) async {
    if (!await isOnline()) {
      throw ApiException(
        messageMy: 'အင်တာနက် ချိတ်ဆက်မှု မရှိပါ။ AI လမ်းညွှန်ကို အသုံးပြုရန် အင်တာနက်ချိတ်ဆက်ပါ။',
        messageEn: 'No internet connection. Please connect to chat with the AI Guide.',
        isOffline: true,
      );
    }
    return _api.askBotanicalGuide(question);
  }

  /// ModelViewer အတွက် ဒေတာ Source (asset/file/url) ကို ရှာသည်။
  Future<String> resolveModelSource(PlantModel plant) =>
      _modelCache.resolve(plant);

  /// QR URL တစ်ခုဖြစ်ပါက နောက်ဆုံး Path အပိုင်းကို ယူသည်။
  String _normalizeQr(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null && uri.pathSegments.isNotEmpty) {
        return uri.pathSegments.last;
      }
    }
    return trimmed;
  }

  void _prefetchModels(List<PlantModel> plants) {
    for (final plant in plants.take(30)) {
      unawaited(_modelCache.prefetch(plant));
    }
  }
}
