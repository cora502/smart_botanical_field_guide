import 'package:flutter/material.dart';

/// ဥယျာဉ်၏ သဘာဝအစိမ်းရောင် အရောင်စနစ်။
/// ဤအရောင်များကို UI တစ်ခုလုံးတွင် တူညီစွာ အသုံးပြုသည်။
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF1B5E20);
  static const Color primaryLight = Color(0xFF4C8C4A);
  static const Color secondary = Color(0xFF2E7D32);
  static const Color accent = Color(0xFFF9A825);
  static const Color background = Color(0xFFF3F7F1);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFE8F0E5);
  static const Color textPrimary = Color(0xFF1F2A1E);
  static const Color textSecondary = Color(0xFF5C6B5A);
  static const Color divider = Color(0xFFDCE5D8);
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFEF6C00);
  static const Color danger = Color(0xFFC62828);
  static const Color offline = Color(0xFF6D4C41);
  static const Color modelBackground = Color(0xFFEAF2E6);

  /// `#RRGGBB` ပုံစံ Hex ကို Flutter Color အဖြစ် ပြောင်းသည်။
  static Color fromHex(String? hex, {Color fallback = primary}) {
    if (hex == null) return fallback;
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length != 6) return fallback;
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return fallback;
    return Color(0xFF000000 | value);
  }
}
