import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kandawgyi/cache/local_cache.dart';
import 'package:kandawgyi/cache/seed_loader.dart';
import 'package:kandawgyi/logic/locale/locale_cubit.dart';
import 'package:kandawgyi/logic/plant/plant_bloc.dart';
import 'package:kandawgyi/logic/plant/plant_event.dart';
import 'package:kandawgyi/logic/plant/plant_state.dart';
import 'package:kandawgyi/logic/qr/qr_scanner_cubit.dart';
import 'package:kandawgyi/logic/qr/qr_scanner_state.dart';
import 'package:kandawgyi/logic/sync/sync_cubit.dart';
import 'package:kandawgyi/logic/sync/sync_state.dart';
import 'package:kandawgyi/models/models.dart';
import 'package:kandawgyi/repositories/plant_repository.dart';
import 'package:kandawgyi/services/api_exception.dart';
import 'package:kandawgyi/services/connectivity_service.dart';
import 'package:kandawgyi/services/model_cache_service.dart';
import 'package:kandawgyi/services/plant_api_service.dart';
import 'package:kandawgyi/ui/widgets/qr_code_widget.dart';

PlantModel _samplePlant({
  String id = 'orchid_01',
  String nameMy = 'ရွှေသစ်ခွ',
  String nameEn = 'Golden Dendrobium',
  String family = 'Orchidaceae',
  String zoneId = 'orchid',
}) {
  return PlantModel(
    id: id,
    plantId: id,
    qrCode: id,
    nameMy: nameMy,
    nameEn: nameEn,
    scientificName: 'Dendrobium chrysotoxum',
    family: family,
    zoneId: zoneId,
    zoneNameMy: 'သစ်ခွဥယျာဉ်',
    zoneNameEn: 'Orchid Garden',
    modelUrl: '/static/models/orchid.glb',
    modelSizeMb: 0.08,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

ZoneModel _sampleZone({String id = 'orchid', int count = 1}) {
  return ZoneModel(
    id: id,
    zoneId: id,
    nameMy: 'သစ်ခွဥယျာဉ်',
    nameEn: 'Orchid Garden',
    order: 1,
    plantCount: count,
  );
}

class _FakeConnectivity extends ConnectivityService {
  _FakeConnectivity({this.online = true});

  bool online;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void emitStatus(bool value) {
    online = value;
    _controller.add(value);
  }

  Future<void> dispose() => _controller.close();
}

class _FakeApiService extends PlantApiService {
  _FakeApiService() : super(Dio());

  List<PlantModel> remotePlants = [_samplePlant()];
  List<ZoneModel> remoteZones = [_sampleZone()];
  SyncResultModel? nextSyncResult;
  ApiException? errorToThrow;

  @override
  Future<List<PlantModel>> fetchPlants({
    String? query,
    String? zoneId,
    String? family,
    int pageSize = 100,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return remotePlants;
  }

  @override
  Future<List<ZoneModel>> fetchZones() async {
    if (errorToThrow != null) throw errorToThrow!;
    return remoteZones;
  }

  @override
  Future<PlantModel> fetchPlantById(String plantId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return remotePlants.firstWhere(
      (p) => p.plantId == plantId,
      orElse: () => throw ApiException(
        messageMy: 'မတွေ့ပါ',
        messageEn: 'Not found',
        statusCode: 404,
      ),
    );
  }

  @override
  Future<PlantModel> fetchPlantByQr(String qrCode) async {
    if (errorToThrow != null) throw errorToThrow!;
    return remotePlants.firstWhere(
      (p) => p.qrCode == qrCode || p.plantId == qrCode,
      orElse: () => throw ApiException(
        messageMy: 'မမှန်ကန်သော အပင် QR Code',
        messageEn: 'Invalid Plant QR Code',
        statusCode: 404,
      ),
    );
  }

  @override
  Future<SyncResultModel> sync({DateTime? lastSync}) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextSyncResult ??
        SyncResultModel(
          serverTime: DateTime.utc(2026, 2, 1),
          fullSync: lastSync == null,
          plants: remotePlants,
          zones: remoteZones,
          deletedPlantIds: const [],
          totalChanges: remotePlants.length + remoteZones.length,
        );
  }
}

class _FakeModelCache extends ModelCacheService {
  _FakeModelCache(ConnectivityService connectivity)
    : super(dio: Dio(), connectivity: connectivity);

  @override
  Future<String> resolve(PlantModel plant) async => 'assets/models/orchid.glb';

  @override
  Future<void> prefetch(PlantModel plant) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalCache & SeedLoader', () {
    test('loads bundled seed_data.json with 4 zones and 16 plants', () async {
      final bundle = await SeedLoader().load();
      expect(bundle, isNotNull);
      expect(bundle!.zones.length, 4);
      expect(bundle.plants.length, 16);
    });

    test('saves, upserts, removes, and finds plants offline', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCache(prefs);

      final p1 = _samplePlant(id: 'orchid_01');
      final p2 = _samplePlant(
        id: 'rose_01',
        nameMy: 'နှင်းဆီ',
        nameEn: 'Peace Rose',
        family: 'Rosaceae',
        zoneId: 'rose',
      );
      await cache.savePlants([p1, p2]);
      expect(cache.hasPlantData, isTrue);
      expect(cache.findPlant('ORCHID_01')?.plantId, 'orchid_01');

      await cache.removePlantIds(['rose_01']);
      expect(cache.getPlants().length, 1);
      expect(cache.findPlant('rose_01'), isNull);
    });
  });

  group('QrCodeMatrix', () {
    test('encodes orchid_01 into a valid 21x21 QR matrix', () {
      final matrix = QrCodeMatrix.encode('orchid_01');
      expect(matrix.size, 21);
      // Finder pattern centers and dark module (4*v + 9, 8) = (13, 8)
      expect(matrix.modules[3][3], 1);
      expect(matrix.modules[3][17], 1);
      expect(matrix.modules[17][3], 1);
      expect(matrix.modules[13][8], 1);
    });
  });

  group('ModelCacheService', () {
    test('resolves bundled GLB assets immediately without network wait', () async {
      final connectivity = _FakeConnectivity(online: true);
      final service = ModelCacheService(
        dio: Dio(BaseOptions(baseUrl: 'http://127.0.0.1:59999')),
        connectivity: connectivity,
      );
      final resolved = await service.resolve(_samplePlant(id: 'orchid_01'));
      expect(resolved, 'assets/models/orchid.glb');
      await connectivity.dispose();
    });
  });

  group('PlantRepository Offline-First & Delta Sync', () {
    test('seeds offline on cold start and updates via full/delta sync', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCache(prefs);
      final connectivity = _FakeConnectivity(online: false);
      final api = _FakeApiService();
      final repo = PlantRepository(
        api: api,
        cache: cache,
        modelCache: _FakeModelCache(connectivity),
        connectivity: connectivity,
      );

      // Cold offline start uses bundled seed without marking lastSync
      final seeded = await repo.ensureOfflineSeed();
      expect(seeded, isTrue);
      expect(cache.getPlants().length, 16);
      expect(cache.getLastSync(), isNull);

      // Offline invalid QR throws 404 immediately
      await expectLater(
        () => repo.getPlantByQr('unknown_99'),
        throwsA(isA<ApiException>().having((e) => e.isNotFound, '404', isTrue)),
      );

      // Online delta sync applies additions & soft-deletes
      connectivity.online = true;
      await repo.sync(); // full sync sets lastSync
      expect(cache.getLastSync(), isNotNull);
      expect(cache.getPlants().length, 1);

      api.nextSyncResult = SyncResultModel(
        serverTime: DateTime.utc(2026, 3, 1),
        fullSync: false,
        plants: [
          _samplePlant(
            id: 'rose_01',
            nameMy: 'နှင်းဆီ',
            nameEn: 'Peace Rose',
            family: 'Rosaceae',
            zoneId: 'rose',
          ),
        ],
        zones: [_sampleZone()],
        deletedPlantIds: const ['orchid_01'],
        totalChanges: 2,
      );
      final delta = await repo.sync();
      expect(delta.fullSync, isFalse);
      expect(cache.findPlant('orchid_01'), isNull);
      expect(cache.findPlant('rose_01'), isNotNull);

      await connectivity.dispose();
    });
  });

  group('BLoC & Cubits', () {
    test('PlantBloc filters visiblePlants without affecting featuredPlants', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCache(prefs);
      final connectivity = _FakeConnectivity(online: true);
      final api = _FakeApiService()
        ..remotePlants = [
          _samplePlant(id: 'orchid_01', zoneId: 'orchid'),
          _samplePlant(
            id: 'rose_01',
            nameMy: 'နှင်းဆီ',
            nameEn: 'Peace Rose',
            family: 'Rosaceae',
            zoneId: 'rose',
          ),
        ];
      final repo = PlantRepository(
        api: api,
        cache: cache,
        modelCache: _FakeModelCache(connectivity),
        connectivity: connectivity,
      );
      final bloc = PlantBloc(repo);

      bloc.add(const LoadPlants());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.status, PlantStatus.loaded);
      expect(bloc.state.featuredPlants.length, 2);

      bloc.add(const FilterByZone('rose'));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(bloc.state.visiblePlants.length, 1);
      expect(bloc.state.visiblePlants.first.plantId, 'rose_01');
      // Featured plants stay intact for HomeScreen!
      expect(bloc.state.featuredPlants.length, 2);

      connectivity.emitStatus(false);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(bloc.state.isOffline, isTrue);

      await bloc.close();
      await connectivity.dispose();
    });

    test('QrScannerCubit handles valid, URL, invalid format, and 404 QR codes', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCache(prefs);
      final connectivity = _FakeConnectivity(online: true);
      final api = _FakeApiService();
      final repo = PlantRepository(
        api: api,
        cache: cache,
        modelCache: _FakeModelCache(connectivity),
        connectivity: connectivity,
      );
      final cubit = QrScannerCubit(repo);

      await cubit.handleCode('!');
      expect(cubit.state.status, QrScannerStatus.invalid);

      cubit.reset();
      await cubit.handleCode('https://kandawgyi.org/plants/orchid_01');
      expect(cubit.state.status, QrScannerStatus.found);
      expect(cubit.state.plant?.plantId, 'orchid_01');

      cubit.reset();
      await cubit.handleCode('does_not_exist');
      expect(cubit.state.status, QrScannerStatus.invalid);

      await cubit.close();
      await connectivity.dispose();
    });

    test('SyncCubit & LocaleCubit manage sync state and language toggle', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCache(prefs);
      final connectivity = _FakeConnectivity(online: true);
      final api = _FakeApiService();
      final repo = PlantRepository(
        api: api,
        cache: cache,
        modelCache: _FakeModelCache(connectivity),
        connectivity: connectivity,
      );

      final syncCubit = SyncCubit(repo);
      await syncCubit.sync();
      expect(syncCubit.state.status, SyncStatus.success);
      expect(syncCubit.state.changeCount, 2);

      final localeCubit = LocaleCubit(cache);
      expect(localeCubit.state, const Locale('my'));
      await localeCubit.toggle();
      expect(localeCubit.state, const Locale('en'));

      await syncCubit.close();
      await localeCubit.close();
      await connectivity.dispose();
    });
  });
}
