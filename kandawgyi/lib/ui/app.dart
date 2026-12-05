import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../constants/app_theme.dart';
import '../logic/locale/locale_cubit.dart';
import 'screens/home_screen.dart';

/// Kandawgyi Botanical Field Guide အက်ပလီကေးရှင်း၏ အမြစ် Widget။
class KandawgyiApp extends StatelessWidget {
  const KandawgyiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<LocaleCubit, Locale>(
      builder: (context, locale) {
        return MaterialApp(
          title: 'Kandawgyi Botanical Field Guide',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          locale: locale,
          supportedLocales: const [Locale('my'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const HomeScreen(),
        );
      },
    );
  }
}
