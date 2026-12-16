import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cache/local_cache.dart';
import 'logic/locale/locale_cubit.dart';
import 'logic/plant/plant_bloc.dart';
import 'logic/sync/sync_cubit.dart';
import 'repositories/plant_repository.dart';
import 'services/connectivity_service.dart';
import 'services/dio_client.dart';
import 'services/model_cache_service.dart';
import 'services/plant_api_service.dart';
import 'ui/app.dart';

/// အက်ပလီကေးရှင်း စတင်ရာ Entry Point။
///
/// ဤနေရာတွင် Service များ၊ Repository နှင့် BLoC/Cubit များကို
/// တစ်ကြိမ်သာ ဖန်တီးပြီး Widget Tree အနှံ့ ပံ့ပိုးပေးသည်။
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  final preferences = await SharedPreferences.getInstance();
  final cache = LocalCache(preferences);
  final dioClient = DioClient();
  final connectivity = ConnectivityService();
  final modelCache = ModelCacheService(
    dio: dioClient.dio,
    connectivity: connectivity,
  );
  final apiService = PlantApiService(dioClient.dio);
  final repository = PlantRepository(
    api: apiService,
    cache: cache,
    modelCache: modelCache,
    connectivity: connectivity,
  );

  // ပထမဆုံး အော့ဖ်လိုင်းဖွင့်ချိန်အတွက် Bundled Seed ဒေတာကို ကြိုတင်ထည့်သည်။
  await repository.ensureOfflineSeed();

  // အွန်လိုင်းရရှိပါက နောက်ခံတွင် Server နှင့် Sync လုပ်သည်။
  unawaited(_warmUp(repository));

  runApp(
    MultiRepositoryProvider(
      providers: [RepositoryProvider<PlantRepository>.value(value: repository)],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<LocaleCubit>(create: (_) => LocaleCubit(cache)),
          BlocProvider<PlantBloc>(create: (_) => PlantBloc(repository)),
          BlocProvider<SyncCubit>(create: (_) => SyncCubit(repository)),
        ],
        child: const KandawgyiApp(),
      ),
    ),
  );
}

/// အက်ပလီကေးရှင်း စတင်ချိန်တွင် Cache နှင့် Server မှ ဒေတာကို ကြိုတင်ရယူသည်။
Future<void> _warmUp(PlantRepository repository) async {
  try {
    if (!repository.cache.hasPlantData) {
      await repository.getPlants();
    }
    if (repository.cache.getZones().isEmpty) {
      await repository.getZones();
    }
    if (await repository.isOnline()) {
      await repository.sync();
    }
  } catch (_) {
    // အင်တာနက်မရှိပါက Cache ဒေတာဖြင့် ဆက်လက် အသုံးပြုနိုင်သည်။
  }
} 
