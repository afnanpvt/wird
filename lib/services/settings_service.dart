import 'package:hive/hive.dart';

import '../models/quran_script.dart';
import '../models/reciter.dart';
import '../models/scenery.dart';
import '../models/translation_language.dart';
import 'hive_service.dart';

/// Persisted values: 'system', 'light', 'dark'.
enum AppThemeMode { system, light, dark }

class SettingsService {
  Box get _box => Hive.box(HiveBoxes.settings);

  String? getName() => _box.get('name') as String?;

  Future<void> saveName(String name) => _box.put('name', name.trim());

  /// Core profile identity, available regardless of whether Friends is
  /// ever enabled - see models/avatar_seeds.dart for the fixed picker set.
  /// Null means "never chosen one yet" (pre-onboarding-update installs, or
  /// mid-onboarding before the avatar step completes).
  String? getAvatarSeed() => _box.get('avatarSeed') as String?;

  Future<void> saveAvatarSeed(String seed) => _box.put('avatarSeed', seed);

  AppThemeMode getThemeMode() {
    final value = _box.get('themeMode') as String? ?? 'light';
    return AppThemeMode.values.firstWhere((m) => m.name == value, orElse: () => AppThemeMode.light);
  }

  Future<void> saveThemeMode(AppThemeMode mode) => _box.put('themeMode', mode.name);

  bool getUseSimpleTranslation() => _box.get('useSimpleTranslation') as bool? ?? false;

  Future<void> saveUseSimpleTranslation(bool value) => _box.put('useSimpleTranslation', value);

  TranslationLanguage getTranslationLanguage() {
    final value = _box.get('translationLanguage') as String?;
    return TranslationLanguage.values.firstWhere((l) => l.name == value, orElse: () => TranslationLanguage.english);
  }

  Future<void> saveTranslationLanguage(TranslationLanguage value) => _box.put('translationLanguage', value.name);

  /// Null means a new place as the reader goes on.
  Scenery? getScenery() => Scenery.values.asNameMap()[_box.get('scenery')];

  Future<void> saveScenery(Scenery? value) => _box.put('scenery', value?.name);

  DateTime? getLastWelcomedDate() {
    final value = _box.get('lastWelcomedDate') as String?;
    return value == null ? null : DateTime.parse(value);
  }

  Future<void> saveLastWelcomedDate(DateTime date) =>
      _box.put('lastWelcomedDate', DateTime(date.year, date.month, date.day).toIso8601String());

  QuranScript getScript() {
    final value = _box.get('quranScript') as String?;
    if (value == null) return QuranScript.indoPakNastaleeq;
    return QuranScript.values.firstWhere((s) => s.name == value, orElse: () => QuranScript.indoPakNastaleeq);
  }

  Future<void> saveScript(QuranScript script) => _box.put('quranScript', script.name);

  bool getHasCompletedOnboarding() => _box.get('hasCompletedOnboarding') as bool? ?? false;

  Future<void> saveHasCompletedOnboarding() => _box.put('hasCompletedOnboarding', true);

  bool getHasSeenCoachTour() => _box.get('hasSeenCoachTour') as bool? ?? false;

  Future<void> saveHasSeenCoachTour() => _box.put('hasSeenCoachTour', true);

  double getFontScale() => _box.get('fontScale') as double? ?? 1.0;

  Future<void> saveFontScale(double scale) => _box.put('fontScale', scale);

  bool getShowTranslation() => _box.get('showTranslation') as bool? ?? true;

  Future<void> saveShowTranslation(bool value) => _box.put('showTranslation', value);

  bool getShowTransliteration() => _box.get('showTransliteration') as bool? ?? false;

  Future<void> saveShowTransliteration(bool value) => _box.put('showTransliteration', value);

  Reciter getReciter() {
    final value = _box.get('reciter') as String?;
    if (value == null) return Reciter.yasserAlDosari;
    return Reciter.values.firstWhere((r) => r.name == value, orElse: () => Reciter.yasserAlDosari);
  }

  Future<void> saveReciter(Reciter reciter) => _box.put('reciter', reciter.name);

  int getKahfAyahNumber() => _box.get('kahfAyahNumber') as int? ?? 1;

  Future<void> saveKahfAyahNumber(int ayahNumber) => _box.put('kahfAyahNumber', ayahNumber);

  bool getRemindersEnabled() => _box.get('remindersEnabled') as bool? ?? false;

  Future<void> saveRemindersEnabled(bool value) => _box.put('remindersEnabled', value);

  /// 'smart', 'prayer' or 'custom'. Anyone who switched reminders on before
  /// there was a choice has prayer times.
  String getReminderMode() => _box.get('reminderMode') as String? ?? 'prayer';

  Future<void> saveReminderMode(String mode) => _box.put('reminderMode', mode);

  /// Minutes after midnight for the 'custom' mode.
  int getReminderMinutes() => _box.get('reminderMinutes') as int? ?? 20 * 60;

  Future<void> saveReminderMinutes(int minutes) => _box.put('reminderMinutes', minutes);

  /// Where listening last got to: surah number and ayah index.
  (int, int)? getListeningPoint() {
    final surah = _box.get('listeningSurah') as int?;
    return surah == null ? null : (surah, _box.get('listeningAyahIndex') as int? ?? 0);
  }

  Future<void> saveListeningPoint(int surah, int ayahIndex) =>
      _box.putAll({'listeningSurah': surah, 'listeningAyahIndex': ayahIndex});

  bool getAlertsAsked() => _box.get('alertsAsked') as bool? ?? false;

  Future<void> saveAlertsAsked() => _box.put('alertsAsked', true);

  /// Last known coarse location, kept only on this device for computing
  /// prayer times - never uploaded anywhere.
  (double, double)? getReminderCoords() {
    final lat = _box.get('reminderLat') as double?;
    final lng = _box.get('reminderLng') as double?;
    return lat == null || lng == null ? null : (lat, lng);
  }

  Future<void> saveReminderCoords(double lat, double lng) async {
    await _box.put('reminderLat', lat);
    await _box.put('reminderLng', lng);
  }
}
