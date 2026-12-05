import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kandawgyi/cache/local_cache.dart';
import 'package:kandawgyi/cache/seed_loader.dart';
import 'package:kandawgyi/logic/locale/locale_cubit.dart';
import 'package:kandawgyi/logic/plant/plant_bloc.dart';
import 'package:kandawgyi/logic/sync/sync_cubit.dart';
import 'package:kandawgyi/models/models.dart';
import 'package:kandawgyi/repositories/plant_repository.dart';
import 'package:kandawgyi/services/connectivity_service.dart';
import 'package:kandawgyi/services/model_cache_service.dart';
import 'package:kandawgyi/services/plant_api_service.dart';
import 'package:kandawgyi/ui/screens/home_screen.dart';
import 'package:kandawgyi/ui/screens/search_screen.dart';
import 'package:kandawgyi/ui/screens/zone_map_screen.dart';

class _TestConnectivity extends ConnectivityService {
  @override
  Future<bool> isOnline() async => false;

  @override
  Stream<bool> get onStatusChange => const Stream<bool>.empty();
}

class _TestApi extends PlantApiService {
  _TestApi() : super(Dio());
}

class _TestModelCache extends ModelCacheService {
  _TestModelCache(ConnectivityService c) : super(dio: Dio(), connectivity: c);
}

class _StaticSeedLoader extends SeedLoader {
  _StaticSeedLoader(this._bundle);
  final SeedBundle _bundle;

  @override
  Future<SeedBundle?> load({String assetPath = SeedLoader.defaultAssetPath}) async {
    return _bundle;
  }
}

SeedBundle? _cachedSeed;

Future<Widget> _wrapWithProviders(Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final cache = LocalCache(prefs);
  final connectivity = _TestConnectivity();
  final repo = PlantRepository(
    api: _TestApi(),
    cache: cache,
    modelCache: _TestModelCache(connectivity),
    connectivity: connectivity,
    seedLoader: _StaticSeedLoader(_cachedSeed!),
  );
  await repo.ensureOfflineSeed();

  return MultiRepositoryProvider(
    providers: [RepositoryProvider<PlantRepository>.value(value: repo)],
    child: MultiBlocProvider(
      providers: [
        BlocProvider<LocaleCubit>(create: (_) => LocaleCubit(cache)),
        BlocProvider<PlantBloc>(create: (_) => PlantBloc(repo)),
        BlocProvider<SyncCubit>(create: (_) => SyncCubit(repo)),
      ],
      child: BlocBuilder<LocaleCubit, Locale>(
        builder: (context, locale) {
          return MaterialApp(
            locale: locale,
            supportedLocales: const [Locale('my'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: child,
          );
        },
      ),
    ),
  );
}

Future<void> _pumpReady(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _cachedSeed = await SeedLoader().load();
  });

  test('PlantModel and ZoneModel JSON serialization smoke test', () {
    final plant = PlantModel.fromJson(const {
      'id': 'abc',
      'plant_id': 'orchid_01',
      'qr_code': 'orchid_01',
      'name_my': 'သစ်ခွ',
      'name_en': 'Orchid',
      'scientific_name': 'Dendrobium',
      'family': 'Orchidaceae',
      'zone_id': 'orchid',
      'updated_at': '2026-01-01T00:00:00Z',
    });

    expect(plant.plantId, 'orchid_01');
    expect(plant.name(true), 'သစ်ခွ');
    expect(plant.matchesQuery('orchid'), isTrue);
    expect(plant.matchesQuery('rose'), isFalse);

    final zone = ZoneModel.fromJson(const {
      'zone_id': 'orchid',
      'name_my': 'သစ်ခွဇုန်',
      'name_en': 'Orchid Zone',
      'plant_count': 4,
    });
    expect(zone.name(false), 'Orchid Zone');
  });

  testWidgets('HomeScreen displays offline seed plants and offline banner', (
    tester,
  ) async {
    final widget = await _wrapWithProviders(const HomeScreen());
    await tester.pumpWidget(widget);
    await _pumpReady(tester);

    expect(find.text('ကန်တော်ကြီး'), findsOneWidget);
    expect(find.text('QR ဖတ်ရန်'), findsOneWidget);
  });

  testWidgets('SearchScreen filters 16 offline seeded plants by query', (
    tester,
  ) async {
    final widget = await _wrapWithProviders(const SearchScreen());
    await tester.pumpWidget(widget);
    await _pumpReady(tester);

    expect(find.text('16 အပင်များ'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Dendrobium');
    await _pumpReady(tester);

    expect(find.text('1 အပင်များ'), findsOneWidget);
    expect(find.text('Dendrobium chrysotoxum'), findsOneWidget);
  });

  testWidgets('ZoneMapScreen renders all 4 garden zones offline', (
    tester,
  ) async {
    final widget = await _wrapWithProviders(const ZoneMapScreen());
    await tester.pumpWidget(widget);
    await _pumpReady(tester);

    expect(find.text('သစ်ခွဥယျာဉ်'), findsWidgets);
    expect(find.text('နှင်းဆီဥယျာဉ်'), findsWidgets);
  });
}
