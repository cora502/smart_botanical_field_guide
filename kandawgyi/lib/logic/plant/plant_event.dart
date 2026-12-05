import 'package:flutter/foundation.dart';

import '../../models/plant_model.dart';

/// `PlantBloc` သို့ ပေးပို့သော Event များ။
@immutable
sealed class PlantEvent {
  const PlantEvent();
}

/// Cache နှင့် လိုအပ်ပါက Server မှ အပင်စာရင်း ရယူသည်။
class LoadPlants extends PlantEvent {
  const LoadPlants({this.silent = false});
  final bool silent;
}

/// `/sync` ကို ခေါ်ပြီး ဒေတာအသစ်များ ရယူသည်။
class RefreshPlants extends PlantEvent {
  const RefreshPlants();
}

/// ရှာဖွေစာသား ပြောင်းလဲသည်။
class SearchPlants extends PlantEvent {
  const SearchPlants(this.query);
  final String query;
}

/// ဇုန်အလိုက် Filter လုပ်သည်။
class FilterByZone extends PlantEvent {
  const FilterByZone(this.zoneId);
  final String zoneId;

  bool get isCleared => zoneId.isEmpty;
}

/// မျိုးရင်းအလိုက် Filter လုပ်သည်။
class FilterByFamily extends PlantEvent {
  const FilterByFamily(this.family);
  final String family;
}

/// Filter အားလုံး ရှင်းလင်းသည်။
class ClearFilters extends PlantEvent {
  const ClearFilters();
}

/// အပင်အသေးစိတ် ရယူသည်။
class LoadPlantDetail extends PlantEvent {
  const LoadPlantDetail(this.plantId, {this.forceRefresh = false});
  final String plantId;
  final bool forceRefresh;
}

/// ရှာဖွေမှုရလဒ်မှ အပင်ကို တိုက်ရိုက် သတ်မှတ်သည် (Detail Screen အတွက်)။
class SetDetailPlant extends PlantEvent {
  const SetDetailPlant(this.plant);
  final PlantModel plant;
}

/// ရွေးထားသော အပင်အသေးစိတ်ကို ရှင်းလင်းသည်။
class ClearPlantDetail extends PlantEvent {
  const ClearPlantDetail();
}

/// အင်တာနက်ချိတ်ဆက်မှု အခြေအနေ ပြောင်းလဲသည့် Event။
class ConnectivityChanged extends PlantEvent {
  const ConnectivityChanged(this.isOnline);
  final bool isOnline;
}
