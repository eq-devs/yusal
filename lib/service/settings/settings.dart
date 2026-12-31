import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/localization/messages_en.dart';
import 'package:yusal/localization/messages_ky_uz.dart';
import 'package:yusal/localization/messages_ru.dart';
import 'package:yusal/service/haptics/haptic.dart';

/// Chinese, Kazakh, Russian, English, Kyrgyz and Uzbek, everywhere in the
/// app.
enum AppLang { zh, kk, ru, en, ky, uz }

/// Each language named in itself, in the order the pickers list them.
const languageNames = [
  (AppLang.kk, 'Қазақша'),
  (AppLang.ru, 'Русский'),
  (AppLang.zh, '中文'),
  (AppLang.en, 'English'),
  (AppLang.ky, 'Кыргызча'),
  (AppLang.uz, 'Oʻzbekcha'),
];

enum ThemeChoice { auto, day, night }

/// Interface language, colour theme, whether the editor shows its
/// professional pages and whether touches are felt, kept across launches.
@immutable
class Settings {
  const Settings(
      {this.lang = AppLang.zh,
      this.theme = ThemeChoice.auto,
      this.pro = false,
      this.haptics = true});
  final AppLang lang;
  final ThemeChoice theme;

  /// The editor's professional pages (openings and quantities, build
  /// schedule, construction details, heating) are listed. Off by default:
  /// most people only draw, look in 3D and read the estimate.
  final bool pro;

  /// The phone answers touches with haptics (see `Haptic`). On unless the
  /// user turns it off.
  final bool haptics;

  Settings copyWith(
          {AppLang? lang, ThemeChoice? theme, bool? pro, bool? haptics}) =>
      Settings(
          lang: lang ?? this.lang,
          theme: theme ?? this.theme,
          pro: pro ?? this.pro,
          haptics: haptics ?? this.haptics);

  @override
  bool operator ==(Object other) =>
      other is Settings &&
      other.lang == lang &&
      other.theme == theme &&
      other.pro == pro &&
      other.haptics == haptics;

  @override
  int get hashCode => Object.hash(lang, theme, pro, haptics);
}

/// The language [tr] and [tr3] answer in: plain functions called from
/// everywhere (pages, painters, voice), so it is a plain variable that
/// [settingsProvider] keeps equal to its own. Chinese until [loadSettings].
AppLang appLang = AppLang.zh;

/// Tells whoever writes in the app's language for it (push texts) that it
/// changed.
final appLangChanges = ValueNotifier<AppLang>(appLang);

/// The theme choice the app starts with; [loadSettings] reads the saved one.
ThemeChoice appTheme = ThemeChoice.auto;

/// Whether the editor starts with its professional pages listed;
/// [loadSettings] reads the saved choice.
bool appPro = false;

/// Reads the saved choices, before the first frame.
Future<void> loadSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final savedLang = prefs.getString('house-lang');
    final savedTheme = prefs.getString('house-theme');
    appLang = AppLang.values.where((l) => l.name == savedLang).firstOrNull ??
        switch (PlatformDispatcher.instance.locale.languageCode) {
          'zh' => AppLang.zh,
          'ru' => AppLang.ru,
          'en' => AppLang.en,
          'ky' => AppLang.ky,
          'uz' => AppLang.uz,
          _ => AppLang.kk,
        };
    appTheme =
        ThemeChoice.values.where((t) => t.name == savedTheme).firstOrNull ??
            ThemeChoice.auto;
    appPro = prefs.getBool('house-pro') ?? false;
    Haptic.enabled = prefs.getBool('house-haptics') ?? true;
  } catch (_) {
    /* Storage unavailable: keep the defaults. */
  }
  tellLaunchScreen(appTheme);
}

/// Tells the phone the theme chosen in the app, so the next launch screen
/// (drawn before any Dart runs) is already day or night like the app.
/// Android and iOS only; a no-op elsewhere and in tests.
void tellLaunchScreen(ThemeChoice choice) {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return;
  }
  const MethodChannel('yusal/theme')
      .invokeMethod<void>('set', choice.name)
      .catchError((Object error) {
    // No platform side (tests): the launch screen keeps the phone's theme.
    debugPrint('launch screen theme: $error');
  });
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<Settings> {
  @override
  Settings build() => Settings(
      lang: appLang, theme: appTheme, pro: appPro, haptics: Haptic.enabled);

  void setLang(AppLang value) {
    if (value == state.lang) return;
    appLang = value;
    state = state.copyWith(lang: value);
    appLangChanges.value = value;
    _save('house-lang', value.name);
  }

  void setTheme(ThemeChoice value) {
    if (value == state.theme) return;
    appTheme = value;
    state = state.copyWith(theme: value);
    _save('house-theme', value.name);
    tellLaunchScreen(value);
  }

  void setPro(bool value) {
    if (value == state.pro) return;
    appPro = value;
    state = state.copyWith(pro: value);
    _saveBool('house-pro', value);
  }

  /// Turning haptics on is answered with one, so the switch is felt.
  void setHaptics(bool value) {
    if (value == state.haptics) return;
    Haptic.enabled = value;
    if (value) Haptic.tap();
    state = state.copyWith(haptics: value);
    _saveBool('house-haptics', value);
  }

  static void _saveBool(String key, bool value) =>
      SharedPreferences.getInstance()
          .then((p) => p.setBool(key, value))
          .catchError((_) => false);

  static void _save(String key, String value) => SharedPreferences.getInstance()
      .then((p) => p.setString(key, value))
      .catchError((_) => false);
}

/// Rebuilds [context] when the language changes: the app's locale follows
/// it, so this is the same signal Flutter's own texts use.
void watchLang(BuildContext context) => Localizations.localeOf(context);

/// Cyrillic interface: Kazakh, Russian or Kyrgyz (Cyrillic units such as
/// м², and words like "млн").
bool get isKk =>
    appLang == AppLang.kk || appLang == AppLang.ru || appLang == AppLang.ky;

bool get isRu => appLang == AppLang.ru;

bool get isEn => appLang == AppLang.en;

bool get isKy => appLang == AppLang.ky;

bool get isUz => appLang == AppLang.uz;

/// Any interface but Chinese: names and numbers are written the Western
/// way (no 万, Latin or Cyrillic units).
bool get isWestern => appLang != AppLang.zh;

/// A Chinese / Kazakh pair from a table (names of furniture, stages,
/// checklists). The Kazakh text is the key: Russian is looked up in
/// [ruText], English in [enText], Kyrgyz in [kyText] and Uzbek in
/// [uzText]; strings written at a call use [tr3] instead.
String tr(String zh, String kk) => switch (appLang) {
      AppLang.zh => zh,
      AppLang.kk => kk,
      AppLang.ru => ruText(kk),
      AppLang.en => enText(kk) ?? ruText(kk),
      AppLang.ky => kyText(kk) ?? ruText(kk),
      AppLang.uz => uzText(kk) ?? ruText(kk),
    };

/// Platform strings, written at the call in Chinese, Kazakh, Russian,
/// English, and optionally Kyrgyz and Uzbek. Where Kyrgyz or Uzbek is
/// missing the Russian is shown, which both audiences read.
String tr3(String zh, String kk, String ru, String? en,
        {String? ky, String? uz}) =>
    switch (appLang) {
      AppLang.zh => zh,
      AppLang.kk => kk,
      AppLang.ru => ru,
      AppLang.en => en ?? ru,
      AppLang.ky => ky ?? ru,
      AppLang.uz => uz ?? ru,
    };

/// The words on the buttons every screen has.
String get cancelText => tr3('取消', 'Болдырмау', 'Отмена', 'Cancel', ky: 'Жокко чыгаруу', uz: 'Bekor qilish');
String get deleteText => tr3('删除', 'Жою', 'Удалить', 'Delete', ky: 'Өчүрүү', uz: 'Oʻchirish');
String get okText => tr3('确定', 'Жарайды', 'ОК', 'OK', ky: 'OK', uz: 'OK');
String get closeText => tr3('关闭', 'Жабу', 'Закрыть', 'Close', ky: 'Жабуу', uz: 'Yopish');
String get retryText => tr3('重试', 'Қайталау', 'Повторить', 'Retry', ky: 'Кайталоо', uz: 'Qayta urinish');
String get sendText => tr3('发送', 'Жіберу', 'Отправить', 'Send', ky: 'Жөнөтүү', uz: 'Yuborish');

/// Between items of a list: 、 in Chinese, a comma elsewhere.
String get listSep => tr3('、', ', ', ', ', ', ', ky: ', ', uz: ', ');

/// Kazakh, Russian, Kyrgyz and Uzbek write decimals with a comma.
String dec(String number) =>
    isWestern && !isEn ? number.replaceAll('.', ',') : number;

/// Whole number in groups of three split by a space, in every language:
/// 1250000 → "1 250 000". Used for money and other large amounts. The
/// space never breaks: a sum is not cut in two at the end of a line.
String groupDigits(num value) {
  final digits = value.round().abs().toString();
  final out = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('\u00a0');
    out.write(digits[i]);
  }
  return out.toString();
}

/// A large amount in Chinese: 万 up to 亿, then 亿 with one decimal, so
/// 11.5 亿 never reads "115195 万".
String wan(num v) {
  // Decided on the rounded figure, so 99 995 000 reads 1.0 亿, not 10000 万.
  final w = (v / 1e4).round();
  return w < 10000 ? '$w\u00a0万' : '${(v / 1e8).toStringAsFixed(1)}\u00a0亿';
}

/// An amount in a few figures: thousands below a million, then millions
/// (万 in Chinese). Decided on the rounded figure, so 999 600 reads 1,0 млн,
/// not "1 000 000".
String fewFigures(num v) {
  final k = (v / 1000).round() * 1000;
  if (k < 1e6) return groupDigits(k);
  final m = (v / 1e6).toStringAsFixed(1);
  if (isKk) return '${dec(m)}\u00a0млн';
  if (isUz) return '${dec(m)}\u00a0mln';
  if (isEn) return '${m}M';
  return wan(v);
}

/// An amount with no more figures than an estimate has: whole millions, a
/// tenth of one below ten. [down] for a sum that is at least so much.
String roughFigures(num v, {bool down = false}) {
  num whole(num x) => down ? x.floor() : x.round();
  final step = v >= 1e7 ? 1e6 : 1e5;
  if (v < 1e6) return groupDigits(whole(v / 1e4) * 10000);
  final n = whole(v / step) * step;
  final m = (n / 1e6).toStringAsFixed(n >= 1e7 ? 0 : 1);
  if (isKk) return '${dec(m)} млн';
  if (isUz) return '${dec(m)} mln';
  if (isEn) return '${m}M';
  return wan(n);
}

/// Metres from millimetres, two decimals: 3600 → "3.60".
String m2dp(num mm) => dec((mm / 1000).toStringAsFixed(2));

String get unitM => tr3('米', 'м', 'м', 'm', ky: 'м', uz: 'm');
String get unitM2 => tr3('㎡', 'м²', 'м²', 'm²', ky: 'м²', uz: 'm²');
String get unitM3 => tr3('m³', 'м³', 'м³', 'm³', ky: 'м³', uz: 'm³');
String get unitMm => tr3('mm', 'мм', 'мм', 'mm', ky: 'мм', uz: 'mm');
String get unitPcs => tr3('个', 'дана', 'шт.', 'pcs', ky: 'даана', uz: 'dona');

/// Floors named automatically ("一楼", "二楼 副本") are stored in Chinese and
/// shown in the interface language; a name the user typed is kept.
String floorDisplayName(String name) {
  const numerals = '一二三四五六七八九十';
  final m = RegExp(r'^([一二三四五六七八九十])楼( 副本)?$').firstMatch(name);
  if (m == null || !isWestern) return name;
  final n = numerals.indexOf(m[1]!) + 1;
  if (isEn) return 'Floor $n${m[2] == null ? '' : ' (copy)'}';
  if (isRu) return '$n-й этаж${m[2] == null ? '' : ' (копия)'}';
  if (isKy) return '$n-кабат${m[2] == null ? '' : ' (көчүрмө)'}';
  if (isUz) return '$n-qavat${m[2] == null ? '' : ' (nusxa)'}';
  return '$n-қабат${m[2] == null ? '' : ' (көшірме)'}';
}
