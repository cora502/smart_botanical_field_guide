import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../models/plant_model.dart';
import '../../repositories/plant_repository.dart';
import '../../services/api_exception.dart';
import 'plant_event.dart';
import 'plant_state.dart';

/// အပင်စာရင်း၊ ရှာဖွေမှု၊ Filter နှင့် Detail ကို စီမံသော BLoC။
class PlantBloc extends Bloc<PlantEvent, PlantState> {
  PlantBloc(this._repository) : super(const PlantState()) {
    on<LoadPlants>(_onLoadPlants);
    on<RefreshPlants>(_onRefreshPlants);
    on<SearchPlants>(_onSearchPlants);
    on<FilterByZone>(_onFilterByZone);
    on<FilterByFamily>(_onFilterByFamily);
    on<ClearFilters>(_onClearFilters);
    on<LoadPlantDetail>(_onLoadPlantDetail);
    on<SetDetailPlant>(_onSetDetailPlant);
    on<ClearPlantDetail>(_onClearPlantDetail);
    on<ConnectivityChanged>(_onConnectivityChanged);

    _connectivitySubscription = _repository.connectivityChanges.listen(
      (online) => add(ConnectivityChanged(online)),
    );
  }

  final PlantRepository _repository;
  StreamSubscription<bool>? _connectivitySubscription;

  @override
  Future<void> close() async {
    await _connectivitySubscription?.cancel();
    return super.close();
  }

  Future<void> _onLoadPlants(LoadPlants event, Emitter<PlantState> emit) async {
    if (!event.silent) {
      emit(state.copyWith(status: PlantStatus.loading, clearError: true));
    }

    try {
      final plants = await _repository.getPlants();
      final zones = await _repository.getZones();
      final isOnline = await _repository.isOnline();
      final lastSync = _repository.cache.getLastSync();
      final selectedPlant = _findMatchingPlant(plants, state.selectedPlant);

      emit(
        state.copyWith(
          status: PlantStatus.loaded,
          allPlants: plants,
          zones: zones,
          selectedPlant: selectedPlant,
          isOffline: !isOnline,
          lastSync: lastSync,
          clearError: true,
        ),
      );
    } catch (error) {
      final messages = _describe(error);
      emit(
        state.copyWith(
          status: state.hasData ? PlantStatus.loaded : PlantStatus.failure,
          isOffline: true,
          errorMy: messages.$1,
          errorEn: messages.$2,
        ),
      );
    }
  }

  Future<void> _onRefreshPlants(
    RefreshPlants event,
    Emitter<PlantState> emit,
  ) async {
    emit(state.copyWith(isRefreshing: true, clearError: true));

    try {
      await _repository.sync();
      final plants = _repository.cache.getPlants();
      final zones = _repository.cache.getZones();
      final lastSync = _repository.cache.getLastSync();
      final selectedPlant = _findMatchingPlant(plants, state.selectedPlant);

      emit(
        state.copyWith(
          status: PlantStatus.loaded,
          allPlants: plants,
          zones: zones,
          selectedPlant: selectedPlant,
          isRefreshing: false,
          isOffline: false,
          lastSync: lastSync,
          clearError: true,
        ),
      );
    } catch (error) {
      final messages = _describe(error);
      emit(
        state.copyWith(
          status: state.hasData ? PlantStatus.loaded : PlantStatus.failure,
          isRefreshing: false,
          isOffline: true,
          errorMy: messages.$1,
          errorEn: messages.$2,
        ),
      );
    }
  }

  void _onSearchPlants(SearchPlants event, Emitter<PlantState> emit) {
    emit(state.copyWith(query: event.query));
  }

  void _onFilterByZone(FilterByZone event, Emitter<PlantState> emit) {
    emit(state.copyWith(zoneId: event.zoneId));
  }

  void _onFilterByFamily(FilterByFamily event, Emitter<PlantState> emit) {
    emit(state.copyWith(selectedFamily: event.family));
  }

  void _onClearFilters(ClearFilters event, Emitter<PlantState> emit) {
    emit(state.copyWith(query: '', zoneId: '', selectedFamily: ''));
  }

  Future<void> _onLoadPlantDetail(
    LoadPlantDetail event,
    Emitter<PlantState> emit,
  ) async {
    emit(state.copyWith(isDetailLoading: true, clearDetailError: true));

    try {
      final plant = await _repository.getPlant(
        event.plantId,
        forceRefresh: event.forceRefresh,
      );
      emit(
        state.copyWith(
          selectedPlant: plant,
          isDetailLoading: false,
          clearDetailError: true,
        ),
      );
    } catch (error) {
      final messages = _describe(error);
      emit(
        state.copyWith(
          isDetailLoading: false,
          detailErrorMy: messages.$1,
          detailErrorEn: messages.$2,
        ),
      );
    }
  }

  void _onSetDetailPlant(SetDetailPlant event, Emitter<PlantState> emit) {
    emit(
      state.copyWith(
        selectedPlant: event.plant,
        isDetailLoading: false,
        clearDetailError: true,
      ),
    );
  }

  void _onClearPlantDetail(ClearPlantDetail event, Emitter<PlantState> emit) {
    emit(state.copyWith(clearSelectedPlant: true, clearDetailError: true));
  }

  void _onConnectivityChanged(
    ConnectivityChanged event,
    Emitter<PlantState> emit,
  ) {
    final offline = !event.isOnline;
    if (state.isOffline == offline) return;
    emit(state.copyWith(isOffline: offline));
  }

  PlantModel? _findMatchingPlant(
    List<PlantModel> plants,
    PlantModel? current,
  ) {
    if (current == null) return null;
    for (final plant in plants) {
      if (plant.plantId == current.plantId) return plant;
    }
    return current;
  }

  /// အမှားအမျိုးအစားအလိုက် မြန်မာ/အင်္ဂလိပ် စာသား ပြန်ပေးသည်။
  (String, String) _describe(Object error) {
    if (error is ApiException) {
      return (error.messageMy, error.messageEn);
    }
    return (
      'ဒေတာ ရယူမှု မအောင်မြင်ပါ။ ထပ်မံကြိုးစားပါ။',
      'Unable to load data. Please try again.',
    );
  }
}
