import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../constants/api_constants.dart';
import '../models/plant_model.dart';
import 'connectivity_service.dart';

/// `.glb` 3D မော်ဒယ်ဖိုင်များကို Local Storage တွင် သိမ်းဆည်းပြီး
/// အော့ဖ်လိုင်းအချိန်တွင် ပြန်လည်အသုံးပြုနိုင်စေသော Service (NFR-02)။
///
/// မော်ဒယ်ရှာဖွေမှု အစီအစဉ် —
/// 1. App ထဲတွင် Bundled ပါဝင်သော မော်ဒယ်ဖြစ်ပါက ချက်ချင်းသုံးသည်။
/// 2. Local Cache တွင် ရှိပါက ချက်ချင်းသုံးသည်။
/// 3. အွန်လိုင်းဖြစ်ပါက ဆာဗာမှ ဒေါင်းလုဒ်လုပ်ပြီး Cache လုပ်သည်။
class ModelCacheService {
  ModelCacheService({required this._dio, required this._connectivity});

  static const int maxModelBytes = 5 * 1024 * 1024; // NFR-01: 5 MB

  final Dio _dio;
  final ConnectivityService _connectivity;
  final Map<String, bool> _assetAvailability = {};
  Future<Set<String>>? _bundledAssetsFuture;

  /// မော်ဒယ် URL အလိုက် ဒေါင်းလုဒ် ထပ်ခါတလဲလဲ မလုပ်ရန်။
  final Map<String, Future<File?>> _pendingDownloads = {};

  /// Flutter Web တွင် Asset များကို `assets/assets/...` လမ်းကြောင်းဖြင့် Serve လုပ်သည်။
  String _assetSrc(String fileName) =>
      kIsWeb ? 'assets/assets/models/$fileName' : 'assets/models/$fileName';

  /// Bundled Asset မဟုတ်ပါက Backend `/static/models/<filename>` URL ကို တည်ဆောက်သည်။
  String _remoteModelUrl(String modelUrl, String fileName) {
    final trimmed = modelUrl.trim();
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('/')) {
      return ApiConstants.resolveUrl(trimmed);
    }
    if (fileName.isNotEmpty) {
      return '${ApiConstants.baseUrl}/static/models/$fileName';
    }
    return trimmed.isEmpty ? '' : ApiConstants.resolveUrl(trimmed);
  }

  /// အပင်တစ်ခုအတွက် ModelViewer ဖွင့်နိုင်မည့် Source ကို ရှာပေးသည်။
  Future<String> resolve(PlantModel plant) async {
    final fileName = _safeFileName(plant.modelFileName);

    // ၁။ App ထဲတွင် Bundled ပါဝင်ပြီးသား မော်ဒယ်ဖြစ်ပါက ချက်ချင်းပြန်ပေးသည် (0ms)။
    if (fileName.isNotEmpty && await _assetExists(fileName)) {
      return _assetSrc(fileName);
    }

    // Flutter Web တွင် dart:io File cache မသုံးဘဲ Remote Backend URL သို့မဟုတ် Bundled Asset သုံးသည်။
    final remoteUrl = _remoteModelUrl(plant.modelUrl, fileName);
    if (kIsWeb) {
      if (remoteUrl.isNotEmpty && await _connectivity.isOnline()) {
        return remoteUrl;
      }
      return _offlineFallback(fileName, plant.zoneId);
    }

    // ၂။ Admin အသစ်တင်ထားသော မော်ဒယ်များကို Local Cache ထဲမှ စစ်သည်။
    final cached = await _cachedFile(fileName);
    if (cached != null) {
      return cached.uri.toString();
    }

    // ၃။ အွန်လိုင်းဖြစ်ပါက Server မှ ဒေါင်းလုဒ်လုပ်ပြီး Cache လုပ်သည်။
    if (remoteUrl.isNotEmpty && await _connectivity.isOnline()) {
      final downloaded = await _downloadModel(remoteUrl, fileName);
      if (downloaded != null) return downloaded.uri.toString();
    }

    return _offlineFallback(fileName, plant.zoneId);
  }

  /// နောက်ခံတွင် မော်ဒယ်ကို ကြိုတင်ဒေါင်းလုဒ်လုပ်သည်။ အမှားဖြစ်လည်း မထိခိုက်ပါ။
  Future<void> prefetch(PlantModel plant) async {
    if (kIsWeb) return;
    try {
      final fileName = _safeFileName(plant.modelFileName);
      if (fileName.isNotEmpty && await _assetExists(fileName)) return;
      final cached = await _cachedFile(fileName);
      if (cached != null) return;
      if (plant.modelUrl.trim().isEmpty) return;
      if (!await _connectivity.isOnline()) return;
      await _downloadModel(plant.modelUrl, fileName);
    } catch (_) {
      // Prefetch သည် နောက်ခံလုပ်ဆောင်ချက်ဖြစ်သဖြင့် UI ကို မထိခိုက်စေရ။
    }
  }

  /// ဒေါင်းလုဒ်လုပ်ထားသော မော်ဒယ်ဖိုင် လမ်းကြောင်း။ မရှိပါက သို့မဟုတ် ပျက်နေပါက null။
  Future<File?> _cachedFile(String fileName) async {
    if (fileName.isEmpty) return null;
    final directory = await _modelDirectory();
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    if (!await file.exists()) return null;
    try {
      final raf = await file.open();
      try {
        final header = await raf.read(4);
        if (_hasGlbHeader(header)) return file;
      } finally {
        await raf.close();
      }
      await file.delete();
    } catch (_) {
      return null;
    }
    return null;
  }

  bool _hasGlbHeader(List<int> bytes) {
    // glTF binary magic header: 'glTF' (0x67, 0x6C, 0x54, 0x46)
    return bytes.length >= 4 &&
        bytes[0] == 0x67 &&
        bytes[1] == 0x6C &&
        bytes[2] == 0x54 &&
        bytes[3] == 0x46;
  }

  Future<Directory> _modelDirectory() async {
    final base = await getApplicationSupportDirectory();
    final directory = Directory('${base.path}${Platform.pathSeparator}models');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<File?> _downloadModel(String modelUrl, String fileName) {
    // တူညီသော ဖိုင်အတွက် တစ်ပြိုင်နက် ဒေါင်းလုဒ် မလုပ်ရန် Future ကို မျှဝေသည်။
    return _pendingDownloads.putIfAbsent(
      fileName.isEmpty ? modelUrl : fileName,
      () => _performDownload(modelUrl, fileName),
    );
  }

  Future<File?> _performDownload(String modelUrl, String fileName) async {
    try {
      final response = await _dio.get<List<int>>(
        ApiConstants.resolveUrl(modelUrl),
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {'Accept': '*/*'},
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty || !_hasGlbHeader(bytes)) return null;
      if (bytes.length > maxModelBytes) {
        // NFR-01 ချိုးဖောက်သော ဖိုင်ကို Cache မလုပ်ပါ။
        return null;
      }

      final directory = await _modelDirectory();
      final target = File(
        '${directory.path}${Platform.pathSeparator}'
        '${fileName.isEmpty ? 'model-${DateTime.now().millisecondsSinceEpoch}.glb' : fileName}',
      );
      await target.writeAsBytes(Uint8List.fromList(bytes), flush: true);
      return target;
    } catch (_) {
      return null;
    } finally {
      if (fileName.isNotEmpty) {
        _pendingDownloads.remove(fileName);
      }
    }
  }

  /// အော့ဖ်လိုင်းတွင် သုံးမည့် Bundled မော်ဒယ်ကို ရွေးသည်။
  Future<String> _offlineFallback(String fileName, String zoneId) async {
    if (fileName.isNotEmpty && await _assetExists(fileName)) {
      return _assetSrc(fileName);
    }

    final zoneModel = switch (zoneId) {
      'orchid' => 'orchid.glb',
      'rose' => 'rose_02-1796962883.glb',
      'medicinal' => 'medicinal.glb',
      'water' => 'waterlily.glb',
      'cherry_zone' => 'cherry_01-1797266412.glb',
      _ => 'sample_plant.glb',
    };
    if (await _assetExists(zoneModel)) return _assetSrc(zoneModel);
    return _assetSrc('sample_plant.glb');
  }

  Future<Set<String>> _loadBundledAssets() {
    return _bundledAssetsFuture ??= () async {
      try {
        final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
        return manifest.listAssets().toSet();
      } catch (_) {
        return <String>{};
      }
    }();
  }

  /// AssetManifest မှတစ်ဆင့် Bundled Asset ရှိ/မရှိ စစ်ဆေးသည် (Web 404 fetch မဖြစ်စေရန်)။
  Future<bool> _assetExists(String fileName) async {
    if (fileName.isEmpty) return false;
    final cached = _assetAvailability[fileName];
    if (cached != null) return cached;

    final assetKey = 'assets/models/$fileName';
    final bundled = await _loadBundledAssets();

    // Web တွင် AssetManifest ကိုသာ အားထားပြီး `assets/assets/...` 404 မဖြစ်စေရ။
    if (kIsWeb) {
      final exists = bundled.contains(assetKey);
      _assetAvailability[fileName] = exists;
      return exists;
    }

    if (bundled.isNotEmpty) {
      final exists = bundled.contains(assetKey);
      _assetAvailability[fileName] = exists;
      return exists;
    }

    // Fallback for test environments where AssetManifest may not be populated.
    try {
      await rootBundle.load(assetKey);
      _assetAvailability[fileName] = true;
      return true;
    } catch (_) {
      _assetAvailability[fileName] = false;
      return false;
    }
  }

  String _safeFileName(String fileName) {
    if (fileName.isEmpty) return '';
    final cleaned = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.toLowerCase().endsWith('.glb') ? cleaned : '';
  }
}
