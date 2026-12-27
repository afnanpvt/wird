import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/feature_flags.dart';
import '../models/backup_snapshot.dart';
import '../models/bookmark.dart';
import '../models/favorite_ayah.dart';
import '../models/quran_script.dart';
import '../models/reciter.dart';
import '../models/scenery.dart';
import '../models/streak_state.dart';
import '../models/translation_language.dart';
import 'backup_service.dart';
import 'bookmarks_service.dart';
import 'favorites_service.dart';
import 'friends_service.dart';
import 'home_widgets.dart';
import 'playback_service.dart';
import 'progress_service.dart';
import 'quran_repository.dart';
import 'reminder_service.dart';
import 'settings_service.dart';
import 'streak_engine.dart' show DayOutcome;
import 'streak_service.dart';

export 'settings_service.dart' show AppThemeMode;
export 'streak_engine.dart' show DayOutcome;

class AppState extends ChangeNotifier {
  final QuranRepository quran = QuranRepository();
  final StreakService _streakService = StreakService();
  final ProgressService _progressService = ProgressService();
  final SettingsService _settingsService = SettingsService();
  final FavoritesService _favoritesService = FavoritesService();
  final ReminderService reminders = ReminderService();
  final BookmarksService _bookmarksService = BookmarksService();
  final FriendsService? _friendsService = FeatureFlags.friendsEnabled ? FriendsService() : null;
  final BackupService? _backupService = FeatureFlags.backupEnabled ? BackupService() : null;

  bool isLoaded = false;
  StreakState streakState = const StreakState();
  List<Bookmark> bookmarks = const [];
  String? userName;
  String? avatarSeed;
  AppThemeMode themeMode = AppThemeMode.light;
  bool useSimpleTranslation = false;
  TranslationLanguage translationLanguage = TranslationLanguage.english;
  Scenery? scenery;
  QuranScript quranScript = QuranScript.indoPakNastaleeq;
  Reciter reciter = Reciter.yasserAlDosari;
  List<FavoriteAyah> favorites = const [];
  double fontScale = 1.0;
  bool showTranslation = true;
  bool showTransliteration = false;
  int kahfAyahNumber = 1;

  Bookmark get defaultBookmark => bookmarks.firstWhere((b) => b.isDefault, orElse: () => bookmarks.first);

  Future<void> init() async {
    quranScript = _settingsService.getScript();
    reciter = _settingsService.getReciter();
    await quran.load(quranScript);
    await _streakService.reconcileToYesterday();
    streakState = _streakService.getState();
    _dayOutcomesCache = null;
    await _bookmarksService.migrateLegacyPosition(_progressService.getLastPosition());
    bookmarks = _bookmarksService.getAll();
    userName = _settingsService.getName();
    avatarSeed = _settingsService.getAvatarSeed();
    themeMode = _settingsService.getThemeMode();
    useSimpleTranslation = _settingsService.getUseSimpleTranslation();
    translationLanguage = _settingsService.getTranslationLanguage();
    scenery = _settingsService.getScenery();
    fontScale = _settingsService.getFontScale();
    showTranslation = _settingsService.getShowTranslation();
    showTransliteration = _settingsService.getShowTransliteration();
    favorites = _favoritesService.getAll();
    kahfAyahNumber = _settingsService.getKahfAyahNumber();
    isLoaded = true;
    notifyListeners();
    unawaited(reminders.reschedule());
    unawaited(HomeWidgets.update(this));
  }

  Future<void> setScript(QuranScript script) async {
    if (script == quranScript) return;
    quranScript = script;
    await quran.load(script);
    await _settingsService.saveScript(script);
    notifyListeners();
    unawaited(HomeWidgets.update(this));
  }

  Future<void> setReciter(Reciter value) async {
    if (value == reciter) return;
    reciter = value;
    await _settingsService.saveReciter(value);
    notifyListeners();
  }

  bool get hasCompletedOnboarding => _settingsService.getHasCompletedOnboarding();

  Future<void> completeOnboarding({required String? name, required QuranScript script, required String avatarSeed}) async {
    userName = name?.trim().isEmpty ?? true ? null : name!.trim();
    await _settingsService.saveName(userName ?? '');
    this.avatarSeed = avatarSeed;
    await _settingsService.saveAvatarSeed(avatarSeed);
    await setScript(script);
    await _settingsService.saveHasCompletedOnboarding();
    notifyListeners();
  }

  /// Changes the avatar from the Profile screen, any time after onboarding -
  /// not gated by Friends (see models/avatar_seeds.dart's doc comment).
  Future<void> setAvatarSeed(String seed) async {
    avatarSeed = seed;
    await _settingsService.saveAvatarSeed(seed);
    notifyListeners();
  }

  /// Whether Home should still ask when to send reminders - only once there
  /// is some reading behind it, and never again after an answer.
  bool get shouldAskAboutAlerts => !_settingsService.getAlertsAsked() && !reminders.enabled && totalAyahsRead > 0;

  Future<void> markAlertsAsked() async {
    await _settingsService.saveAlertsAsked();
    notifyListeners();
  }

  bool get hasSeenCoachTour => _settingsService.getHasSeenCoachTour();

  Future<void> markCoachTourSeen() => _settingsService.saveHasSeenCoachTour();

  Future<void> saveThemeMode(AppThemeMode mode) async {
    themeMode = mode;
    await _settingsService.saveThemeMode(mode);
    notifyListeners();
  }

  Future<void> setUseSimpleTranslation(bool value) async {
    useSimpleTranslation = value;
    await _settingsService.saveUseSimpleTranslation(value);
    notifyListeners();
    unawaited(HomeWidgets.update(this));
  }

  Future<void> setTranslationLanguage(TranslationLanguage value) async {
    translationLanguage = value;
    await _settingsService.saveTranslationLanguage(value);
    notifyListeners();
    unawaited(HomeWidgets.update(this));
  }

  Future<void> setScenery(Scenery? value) async {
    scenery = value;
    notifyListeners();
    await _settingsService.saveScenery(value);
  }

  /// Applies a size straight away without saving it, so text follows the
  /// slider while it is still being dragged. [setFontScale] saves it.
  void previewFontScale(double scale) {
    fontScale = scale;
    notifyListeners();
  }

  Future<void> setFontScale(double scale) async {
    fontScale = scale;
    await _settingsService.saveFontScale(scale);
    notifyListeners();
  }

  Future<void> setShowTranslation(bool value) async {
    showTranslation = value;
    await _settingsService.saveShowTranslation(value);
    notifyListeners();
  }

  Future<void> setShowTransliteration(bool value) async {
    showTransliteration = value;
    await _settingsService.saveShowTransliteration(value);
    notifyListeners();
  }

  /// Updates streak/stats tracking only. Does not touch any bookmark's
  /// position — callers decide separately, via [updateBookmarkPosition],
  /// whether this read should move a bookmark. Returns false if the ayah was
  /// already counted in this sitting (see [StreakService.recordAyahRead]).
  Future<bool> recordAyahRead(int surahNumber, int ayahNumber) => recordAyahsRead(surahNumber, ayahNumber, ayahNumber);

  /// Records a whole run of ayahs at once (the nightly recitation steps) -
  /// one notify and one friends/backup sync for the batch instead of one per
  /// ayah.
  Future<bool> recordAyahsRead(int surahNumber, int fromAyah, int toAyah) async {
    var counted = false;
    for (var n = fromAyah; n <= toAyah; n++) {
      if (await _streakService.recordAyahRead(surahNumber, n, quran.hasanatForAyah(surahNumber, n))) counted = true;
    }
    if (!counted) return false;
    streakState = _streakService.getState();
    _dayOutcomesCache = null;
    notifyListeners();
    unawaited(reminders.onReadToday());
    unawaited(HomeWidgets.update(this));
    unawaited(_syncFriendsStatsIfOptedIn());
    unawaited(_pushBackupIfSignedIn());
    return true;
  }

  /// Fire-and-forget push of this device's stats to Firestore, if (and only
  /// if) this device has ever completed Friends setup - see
  /// FriendsService.hasProfile. Never awaited by callers and never throws
  /// into the reading flow: FriendsService.syncStats already swallows its
  /// own network errors.
  Future<void> _syncFriendsStatsIfOptedIn() async {
    final friends = _friendsService;
    if (friends == null) return;
    if (!await friends.hasProfile()) return;
    await friends.syncStats(
      currentStreak: streakState.currentStreak,
      longestStreak: _streakService.getLongestStreak(),
      ayahsToday: _streakService.ayahsReadToday(),
      hasanatToday: _streakService.hasanatToday(),
      ayahsThisWeek: _streakService.ayahsReadThisWeek(),
      hasanatThisWeek: _streakService.hasanatThisWeek(),
      lastActiveDate: dateKey(DateTime.now()),
      graceAvailable: streakState.graceAvailable,
    );
  }

  /// The service behind Google Sign-In backup/restore, or null if
  /// FeatureFlags.backupEnabled is off - see BackupService's doc. Screens
  /// call sign-in/out/delete directly on this (same pattern FriendsScreen
  /// uses for FriendsService); AppState only owns the parts that need
  /// access to every local service's data - gathering a snapshot to push,
  /// and writing a restored one back.
  BackupService? get backupService => _backupService;

  /// A full snapshot of this device's current reading data, ready to push -
  /// see [BackupSnapshot] for exactly what is and isn't included.
  BackupSnapshot currentBackupSnapshot() => BackupSnapshot(
        streakState: streakState,
        longestStreak: _streakService.getLongestStreak(),
        totalHasanat: totalHasanat,
        totalReadingSeconds: totalReadingSeconds,
        dailyLogs: _streakService.allDailyLogs(),
        dailyHasanat: _streakService.allDailyHasanat(),
        dailyReadingSeconds: _streakService.allDailyReadingSeconds(),
        bookmarks: bookmarks,
        favorites: favorites,
        backedUpAt: DateTime.now().toIso8601String(),
      );

  /// Fire-and-forget push, mirroring [_syncFriendsStatsIfOptedIn]: a no-op
  /// unless this device is actually signed in to backup, and never throws
  /// into the reading flow (BackupService.pushBackup already swallows its
  /// own network errors).
  Future<void> _pushBackupIfSignedIn() async {
    final backup = _backupService;
    if (backup == null || !backup.isSignedIn) return;
    await backup.pushBackup(currentBackupSnapshot());
  }

  /// Overwrites every locally-tracked reading value with a backup snapshot -
  /// only call this after the user has explicitly confirmed the restore
  /// (see BackupScreen), never automatically: it replaces, not merges.
  Future<void> restoreFromBackup(BackupSnapshot snapshot) async {
    await _streakService.restoreFrom(
      state: snapshot.streakState,
      longestStreak: snapshot.longestStreak,
      totalHasanat: snapshot.totalHasanat,
      totalReadingSeconds: snapshot.totalReadingSeconds,
      dailyLogs: snapshot.dailyLogs,
      dailyHasanat: snapshot.dailyHasanat,
      dailyReadingSeconds: snapshot.dailyReadingSeconds,
    );
    await _bookmarksService.restoreAll(snapshot.bookmarks);
    await _favoritesService.restoreAll(snapshot.favorites);
    streakState = _streakService.getState();
    bookmarks = _bookmarksService.getAll();
    favorites = _favoritesService.getAll();
    _dayOutcomesCache = null;
    notifyListeners();
    unawaited(HomeWidgets.update(this));
  }

  Future<void> updateBookmarkPosition(String bookmarkId, int surahNumber, int ayahNumber) async {
    await _bookmarksService.updatePosition(bookmarkId, surahNumber, ayahNumber);
    bookmarks = _bookmarksService.getAll();
    notifyListeners();
    unawaited(_pushBackupIfSignedIn());
  }

  Future<Bookmark> createBookmark({
    required String name,
    required int surahNumber,
    required int ayahNumber,
    required bool isDefault,
  }) async {
    final bookmark = await _bookmarksService.create(
      name: name,
      surahNumber: surahNumber,
      ayahNumber: ayahNumber,
      isDefault: isDefault,
    );
    bookmarks = _bookmarksService.getAll();
    notifyListeners();
    unawaited(_pushBackupIfSignedIn());
    return bookmark;
  }

  Future<void> renameBookmark(String id, String name) async {
    await _bookmarksService.rename(id, name);
    bookmarks = _bookmarksService.getAll();
    notifyListeners();
    unawaited(_pushBackupIfSignedIn());
  }

  Future<void> setDefaultBookmark(String id) async {
    await _bookmarksService.setDefault(id);
    bookmarks = _bookmarksService.getAll();
    notifyListeners();
    unawaited(_pushBackupIfSignedIn());
  }

  /// Refuses to delete the last remaining bookmark — the app always needs
  /// exactly one bookmark so the home screen always has somewhere to point.
  /// If the deleted bookmark was the default, the most recently updated
  /// remaining one is promoted automatically.
  Future<void> deleteBookmark(String id) async {
    if (bookmarks.length <= 1) return;
    final wasDefault = bookmarks.firstWhere((b) => b.id == id).isDefault;
    await _bookmarksService.delete(id);
    bookmarks = _bookmarksService.getAll();
    if (wasDefault && bookmarks.isNotEmpty) {
      await _bookmarksService.setDefault(bookmarks.first.id);
      bookmarks = _bookmarksService.getAll();
    }
    notifyListeners();
    unawaited(_pushBackupIfSignedIn());
  }

  Future<void> saveName(String name) async {
    userName = name.trim().isEmpty ? null : name.trim();
    await _settingsService.saveName(userName ?? '');
    notifyListeners();
  }

  /// 'first' the very first time the app is ever opened, 'back' when
  /// returning on a new calendar day, or null if already shown today.
  String? checkWelcomeModal() {
    final last = _settingsService.getLastWelcomedDate();
    if (last == null) return 'first';
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    return last.isBefore(todayDate) ? 'back' : null;
  }

  Future<void> markWelcomeModalShown() => _settingsService.saveLastWelcomedDate(DateTime.now());

  int get ayahsReadToday => _streakService.ayahsReadToday();
  int get ayahsReadThisWeek => _streakService.ayahsReadThisWeek();
  int get totalAyahsRead => _streakService.totalAyahsRead();
  int get longestStreak => _streakService.getLongestStreak();
  int get totalReadingSeconds => _streakService.getTotalReadingSeconds();
  int get readingSecondsToday => _streakService.readingSecondsToday();
  int get readingSecondsThisWeek => _streakService.readingSecondsThisWeek();
  int get hasanatToday => _streakService.hasanatToday();
  int get hasanatThisWeek => _streakService.hasanatThisWeek();
  int get totalHasanat => _streakService.totalHasanat();

  bool wasReadOnDate(DateTime date) => _streakService.ayahsReadOn(date) > 0;

  int ayahsReadOn(DateTime date) => _streakService.ayahsReadOn(date);
  int hasanatOn(DateTime date) => _streakService.hasanatOn(date);
  List<int> readingSecondsByHour(DateTime date) => _streakService.readingSecondsByHour(date);
  int readingSecondsOn(DateTime date) => _streakService.readingSecondsOn(date);

  /// Full day-by-day maps (key: 'yyyy-MM-dd'), for the calendar screen's
  /// derived insights (best day, average per active day, week-over-week) -
  /// real arithmetic over real numbers already tracked, never an invented
  /// goal or completion percentage. See streak_calendar_screen.dart.
  Map<String, int> get allDailyAyahs => _streakService.allDailyLogs();
  Map<String, int> get allDailyHasanat => _streakService.allDailyHasanat();
  Map<String, int> get allDailyReadingSeconds => _streakService.allDailyReadingSeconds();

  /// The earliest date anything was ever logged as read - null for a
  /// brand-new install with no history yet. Used by the stats screen so it
  /// never shows a heatmap stretching back further than the user's actual
  /// first day with the app.
  DateTime? get earliestLoggedDate => _streakService.earliestLoggedDate();

  Map<DateTime, DayOutcome>? _dayOutcomesCache;

  /// Whether [date] was a plain read day, a miss grace forgave, or a miss
  /// that reset the streak - null for today, the future, or any day before
  /// reading was ever tracked, none of which have a settled outcome.
  DayOutcome? dayOutcome(DateTime date) {
    final earliest = _streakService.earliestLoggedDate();
    if (earliest == null) return null;
    final day = DateTime(date.year, date.month, date.day);
    if (day.isBefore(earliest)) return null;
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final end = DateTime(yesterday.year, yesterday.month, yesterday.day);
    if (day.isAfter(end)) return null;
    _dayOutcomesCache ??= _streakService.dayOutcomes(start: earliest, end: end);
    return _dayOutcomesCache![day];
  }

  Future<void> addReadingSeconds(int seconds) => _streakService.addReadingSeconds(seconds);

  int get sessionCount => _streakService.getSessionCount();

  Future<void> recordSessionStarted() => _streakService.recordSessionStarted();

  /// Looks up [surahNumber]'s ayahs/name and the current reciter, then
  /// starts continuous playback on [playback] - the shared lookup both the
  /// Browse "listen" entry point and the auto-advance-to-next-surah
  /// callback use, so PlaybackService itself never needs to know about
  /// QuranRepository.
  Future<void> playSurah(PlaybackService playback, int surahNumber, {int startAyahIndex = 0}) async {
    final ayahs = quran.ayahsForSurah(surahNumber);
    if (ayahs.isEmpty) return;
    unawaited(ReminderService.ensureNotificationPermission());
    await playback.playSurah(
      surahNumber: surahNumber,
      surahName: quran.surahByNumber(surahNumber).englishName,
      ayahs: ayahs,
      reciter: reciter,
      startAyahIndex: startAyahIndex,
    );
  }

  /// Where listening last got to: surah number and ayah index.
  (int, int)? get listeningPoint => _settingsService.getListeningPoint();

  Future<void> saveListeningPoint(int surahNumber, int ayahIndex) async {
    if (listeningPoint == (surahNumber, ayahIndex)) return;
    await _settingsService.saveListeningPoint(surahNumber, ayahIndex);
  }

  bool isFavorite(int surahNumber, int ayahNumber) =>
      favorites.any((f) => f.surahNumber == surahNumber && f.ayahNumber == ayahNumber);

  Future<void> toggleFavorite(int surahNumber, int ayahNumber) async {
    if (isFavorite(surahNumber, ayahNumber)) {
      await _favoritesService.remove(surahNumber, ayahNumber);
    } else {
      await _favoritesService.add(surahNumber, ayahNumber);
    }
    favorites = _favoritesService.getAll();
    notifyListeners();
    unawaited(_pushBackupIfSignedIn());
  }

  Future<void> updateKahfPosition(int ayahNumber) async {
    if (ayahNumber < 1) ayahNumber = 1;
    if (ayahNumber >= 110) {
      kahfAyahNumber = 1;
    } else {
      kahfAyahNumber = ayahNumber;
    }
    await _settingsService.saveKahfAyahNumber(kahfAyahNumber);
    notifyListeners();
  }
}
