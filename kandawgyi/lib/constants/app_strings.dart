import 'package:flutter/widgets.dart';

/// မြန်မာ/အင်္ဂလိပ် နှစ်ဘာသာ UI စာသားများ (NFR-04)။
///
/// အသုံးပြုပုံ —
/// `context.tr('မြန်မာစာသား', 'English text')`
/// သို့မဟုတ် မကြာခဏသုံးသော စာသားများအတွက် `context.strings.appName` ကို သုံးပါ။
class AppStrings {
  const AppStrings({required this.isMyanmar});

  final bool isMyanmar;

  static AppStrings of(BuildContext context) {
    return AppStrings(
      isMyanmar: Localizations.localeOf(context).languageCode == 'my',
    );
  }

  /// လက်ရှိ ဘာသာစကားအလိုက် စာသားကို ရွေးပေးသည်။
  String t(String myanmar, String english) => isMyanmar ? myanmar : english;

  String get appName =>
      t('ကန်တော်ကြီး ရုက္ခဗေဒလမ်းညွှန်', 'Kandawgyi Field Guide');
  String get appShortName => t('ကန်တော်ကြီး', 'Kandawgyi');
  String get tagline => t(
    'ပြင်ဦးလွင် ကန်တော်ကြီးအမျိုးသားဥယျာဉ်',
    'National Kandawgyi Gardens, Pyin Oo Lwin',
  );

  String get home => t('ပင်မ', 'Home');
  String get search => t('ရှာဖွေရန်', 'Search');
  String get scanQr => t('QR ဖတ်ရန်', 'Scan QR');
  String get zones => t('ဥယျာဉ်ဇုန်များ', 'Garden Zones');
  String get sync => t('ဒေတာ Sync', 'Sync');
  String get retry => t('ပြန်ကြိုးစားရန်', 'Retry');
  String get cancel => t('မလုပ်တော့ပါ', 'Cancel');
  String get close => t('ပိတ်ရန်', 'Close');
  String get all => t('အားလုံး', 'All');
  String get allZones => t('ဇုန်အားလုံး', 'All zones');
  String get allFamilies => t('မျိုးရင်းအားလုံး', 'All families');
  String get plants => t('အပင်များ', 'Plants');
  String get species => t('မျိုးစိတ်', 'species');
  String get plant => t('အပင်', 'Plant');
  String get featured => t('ရွေးချယ်ထားသော အပင်များ', 'Featured plants');
  String get exploreGarden => t('ဥယျာဉ်ကို လေ့လာရန်', 'Explore the garden');
  String get quickActions => t('အမြန်လုပ်ဆောင်ချက်များ', 'Quick actions');
  String get gardenIntro => t(
    'အပင်အနီးရှိ QR Code ကို ဖတ်ပြီး ၃၆၀° 3D မော်ဒယ်နှင့် ရုက္ခဗေဒအချက်အလက်များကို အော့ဖ်လိုင်းတွင်ပင် လေ့လာနိုင်ပါသည်။',
    'Scan the QR code beside a plant to explore its 360° 3D model and botanical details — even offline.',
  );
  String get lastSync => t('နောက်ဆုံး Sync', 'Last sync');
  String get neverSynced => t('မရှိသေးပါ', 'Never');
  String get syncing => t('Sync လုပ်နေသည်...', 'Syncing...');
  String get syncSuccess =>
      t('ဒေတာ အသစ်ပြောင်းပြီးပါပြီ', 'Data updated successfully');
  String get syncUpToDate =>
      t('ဒေတာ အားလုံး နောက်ဆုံးအခြေအနေဖြစ်သည်', 'Everything is up to date');
  String get syncFailed => t('Sync မအောင်မြင်ပါ', 'Sync failed');
  String get offline => t('အော့ဖ်လိုင်း', 'Offline');
  String get online => t('အွန်လိုင်း', 'Online');
  String get offlineBanner => t(
    'အင်တာနက်မရှိပါ။ သိမ်းဆည်းထားသော ဒေတာဖြင့် အသုံးပြုနိုင်ပါသည်။',
    'No internet connection. You can continue with saved data.',
  );
  String get offlineMode => t('အော့ဖ်လိုင်းမုဒ်', 'Offline mode');
  String get searchHint =>
      t('အမည် သို့မဟုတ် မျိုးရင်းဖြင့် ရှာပါ', 'Search by name or family');
  String get filterBy => t('စစ်ထုတ်ရန်', 'Filter by');
  String get clearFilters => t('စစ်ထုတ်မှု ရှင်းရန်', 'Clear filters');
  String get noResults => t('ရှာဖွေမှု ရလဒ် မတွေ့ပါ', 'No results found');
  String get noResultsDesc => t(
    'အခြားအမည် သို့မဟုတ် ဇုန်ကို ရွေးချယ်ကြည့်ပါ။',
    'Try another name, zone or family filter.',
  );
  String get noData => t('ဒေတာ မရှိသေးပါ', 'No data yet');
  String get noDataDesc => t(
    'အင်တာနက်ချိတ်ဆက်ပြီး Sync လုပ်ပါ။',
    'Connect to the internet and sync to download garden data.',
  );
  String get plantCount => t('အပင်မျိုးစိတ်', 'plant species');
  String get viewPlants => t('အပင်များ ကြည့်ရန်', 'View plants');
  String get zoneMap => t('ဥယျာဉ်မြေပုံ', 'Garden map');
  String get zoneMapHint => t(
    'ဇုန်တစ်ခုကို နှိပ်ပြီး ထိုဇုန်ရှိ အပင်များကို ကြည့်ပါ။',
    'Tap a zone to explore its plant collection.',
  );
  String get invalidQr =>
      t('မမှန်ကန်သော အပင် QR Code', 'Invalid Plant QR Code');
  String get invalidQrDesc => t(
    'ဤ QR Code သည် ကန်တော်ကြီးဥယျာဉ်၏ အပင် QR မဟုတ်ပါ။ ထပ်မံကြိုးစားပါ။',
    'This QR code does not belong to a plant in this garden. Please try again.',
  );
  String get scanInstruction => t(
    'အပင်ဆိုင်းဘုတ်ရှိ QR Code ကို မျက်နှာပြင်အတွင်း ထားပါ',
    'Place the plant QR code inside the frame',
  );
  String get flashlight => t('မီးလင်းရန်', 'Flashlight');
  String get validating => t('စစ်ဆေးနေသည်...', 'Validating...');
  String get scanAgain => t('ထပ်မံဖတ်ရန်', 'Scan again');
  String get cameraPermission => t(
    'ကင်မရာအသုံးပြုခွင့် လိုအပ်ပါသည်။ ဆက်တင်မှ ခွင့်ပြုပါ။',
    'Camera permission is required. Please allow it in settings.',
  );
  String get botanicalInfo => t('ရုက္ခဗေဒအချက်အလက်', 'Botanical information');
  String get names => t('အမည်များ', 'Names');
  String get myanmarName => t('မြန်မာအမည်', 'Myanmar name');
  String get englishName => t('အင်္ဂလိပ်အမည်', 'English name');
  String get scientificName => t('Scientific Name', 'Scientific name');
  String get family => t('မျိုးရင်း', 'Family');
  String get gardenZone => t('ဥယျာဉ်ဇုန်', 'Garden zone');
  String get description => t('အကြောင်းအရာ', 'Description');
  String get medicinalUses => t('ဆေးဖက်ဝင် အသုံးပြုမှု', 'Medicinal uses');
  String get ecologicalUses => t('ဂေဟဗေဒ အခန်းကဏ္ဍ', 'Ecological role');
  String get hotspots => t('3D အစိတ်အပိုင်းများ', '3D hotspots');
  String get hotspotsHint => t(
    '3D မော်ဒယ်ပေါ်ရှိ အမှတ်အသားများကို နှိပ်ပြီး အပင်အစိတ်အပိုင်းများကို လေ့လာပါ။',
    'Tap the markers on the 3D model to learn about plant parts.',
  );
  String get qrCode => t('QR Code', 'QR code');
  String get model3d => t('3D မော်ဒယ်', '3D model');
  String get modelLoading =>
      t('3D မော်ဒယ် ဖွင့်နေသည်...', 'Loading 3D model...');
  String get modelError => t(
    '3D မော်ဒယ်ကို ဖွင့်မရပါ။ အော့ဖ်လိုင်းတွင် ထည့်သွင်းထားသော မော်ဒယ်ကို သုံးပါမည်။',
    'Unable to load the 3D model. Using the bundled offline model instead.',
  );
  String get viewerHint => t(
    '၃၆၀° လှည့်ရန် ဆွဲပါ • ချဲ့ရန် နှစ်ချောင်းဖြင့် ဆွဲပါ',
    'Drag to rotate 360° • Pinch to zoom',
  );
  String get modelSize => t('ဖိုင်အရွယ်အစား', 'File size');
  String get aboutGarden => t('ဥယျာဉ်အကြောင်း', 'About the garden');
  String get gardenDescription => t(
    'ကန်တော်ကြီးအမျိုးသားဥယျာဉ်သည် သစ်ခွ၊ နှင်းဆီ၊ ဆေးဖက်ဝင်အပင်နှင့် ရေနေအပင်များ စုဝေးရာ ထင်ရှားသော ရုက္ခဗေဒဥယျာဉ် ဖြစ်ပါသည်။',
    'National Kandawgyi Gardens is a renowned botanical garden featuring orchids, roses, medicinal plants and aquatic species.',
  );
  String get location => t('တည်နေရာ', 'Location');
  String get locationValue =>
      t('ပြင်ဦးလွင်၊ မန္တလေးတိုင်းဒေသကြီး', 'Pyin Oo Lwin, Mandalay Region');
  String get language => t('ဘာသာစကား', 'Language');
  String get myanmar => t('မြန်မာ', 'Myanmar');
  String get english => t('အင်္ဂလိပ်', 'English');
  String get settings => t('ဆက်တင်', 'Settings');
  String get plantNotFound => t('အပင်ကို မတွေ့ပါ', 'Plant not found');
  String get loading => t('ဖွင့်နေသည်...', 'Loading...');
  String get networkError => t(
    'ဆာဗာနှင့် ချိတ်ဆက်မရပါ။ အော့ဖ်လိုင်းဒေတာကို သုံးနေပါသည်။',
    'Cannot reach the server. Using offline data.',
  );
  String get tryOffline => t('အော့ဖ်လိုင်း ကြည့်ရန်', 'View offline');
  String get tapToView => t('အသေးစိတ် ကြည့်ရန် နှိပ်ပါ', 'Tap for details');
  String get allPlants => t('အပင်အားလုံး', 'All plants');
  String get zonePlantList => t('ဇုန်အလိုက် အပင်များ', 'Plants by zone');
  String get searchResults => t('ရှာဖွေမှု ရလဒ်များ', 'Search results');
  String get readyOffline =>
      t('အော့ဖ်လိုင်းအတွက် အသင့်ရှိပါသည်', 'Ready for offline use');
}

/// BuildContext မှ စာသားများကို အလွယ်တကူ ရယူရန် Extension။
extension AppStringsContext on BuildContext {
  AppStrings get strings => AppStrings.of(this);

  /// မြန်မာ/အင်္ဂလိပ် စာသား ရွေးချယ်ရန်။
  String tr(String myanmar, String english) => strings.t(myanmar, english);
}
