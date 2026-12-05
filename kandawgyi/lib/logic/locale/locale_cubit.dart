import 'dart:ui';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cache/local_cache.dart';

/// မြန်မာ/အင်္ဂလိပ် ဘာသာစကား ရွေးချယ်မှုကို စီမံသော Cubit (NFR-04)။
class LocaleCubit extends Cubit<Locale> {
  LocaleCubit(this._cache) : super(_initialLocale(_cache));

  final LocalCache _cache;

  static Locale _initialLocale(LocalCache cache) {
    final code = cache.localeCode;
    if (code == 'en') return const Locale('en');
    return const Locale('my');
  }

  /// လက်ရှိ ဘာသာစကားကို ပြောင်းသည်။
  Future<void> toggle() async {
    final next = state.languageCode == 'my'
        ? const Locale('en')
        : const Locale('my');
    await setLocale(next);
  }

  Future<void> setLocale(Locale locale) async {
    emit(locale);
    await _cache.saveLocaleCode(locale.languageCode);
  }
}
