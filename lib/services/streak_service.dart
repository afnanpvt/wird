import 'package:hive/hive.dart';

import '../models/streak_state.dart';
import 'hive_service.dart';
import 'streak_engine.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String dateKey(DateTime d) {
  final dd = dateOnly(d);
  return '${dd.year.toString().padLeft(4, '0')}-${dd.month.toString().padLeft(2, '0')}-${dd.day.toString().padLeft(2, '0')}';
}

/// Wraps the pure [advanceDay]/[reconcile] state machine with Hive-backed
/// persistence: the streak state itself, a daily ayah-read log (used both to
/// tell reconcile whether a given day was read, and for stats), and the last
/// calendar day the state machine has been advanced through.
class StreakService {
  Box get _streakBox => Hive.box(HiveBoxes.streak);
  Box get _dailyLogsBox => Hive.box(HiveBoxes.dailyLogs);
  Box get _dailyReadingSecondsBox => Hive.box(HiveBoxes.dailyReadingSeconds);
  Box get _dailyHasanatBox => Hive.box(HiveBoxes.dailyHasanat);

  Box get _readingHoursBox => Hive.box(HiveBoxes.readingHours);

  StreakState getState() {
    final map = _streakBox.get('state');
    if (map == null) return const StreakState();
    return StreakState.fromMap(map as Map);
  }

  int getLongestStreak() => _streakBox.get('longestStreak') as int? ?? 0;

  Future<void> _saveState(StreakState state) async {
    await _streakBox.put('state', state.toMap());
    if (state.currentStreak > getLongestStreak()) {
      await _streakBox.put('longestStreak', state.currentStreak);
    }
  }

  /// On first-ever run this defaults to yesterday, not today: it means
  /// "no day has been processed yet", so the state machine still advances
  /// through today the first time the user reads something.
  DateTime getLastProcessedDate() {
    final iso = _streakBox.get('lastProcessedDate') as String?;
    if (iso == null) return dateOnly(DateTime.now()).subtract(const Duration(days: 1));
    return DateTime.parse(iso);
  }

  Future<void> _saveLastProcessedDate(DateTime date) =>
      _streakBox.put('lastProcessedDate', dateOnly(date).toIso8601String());

  bool _wasReadOn(DateTime date) => (_dailyLogsBox.get(dateKey(date)) as int? ?? 0) > 0;

  /// Call on app start. Catches up any missed days strictly before today,
  /// without deciding today's outcome yet since the user may still read today.
  Future<void> reconcileToYesterday() async {
    final today = dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final lastProcessed = getLastProcessedDate();
    if (!lastProcessed.isBefore(yesterday)) return;

    final updated = reconcile(
      state: getState(),
      lastProcessedDate: lastProcessed,
      today: yesterday,
      wasReadOnDate: _wasReadOn,
    );
    await _saveState(updated);
    await _saveLastProcessedDate(yesterday);
  }

  /// How long without any reading before the next read starts a new sitting.
  static const sittingGap = Duration(minutes: 5);

  /// Marks the reader as active until [now], having been reading for the last
  /// [span]. A gap longer than [sittingGap], or a new calendar day, starts a
  /// new sitting in which every ayah can be earned again. Kept in Hive so
  /// closing and reopening the app straight away continues the same sitting.
  void _touchSitting(DateTime now, [Duration span = Duration.zero]) {
    final last = DateTime.fromMillisecondsSinceEpoch(_streakBox.get('sittingAt') as int? ?? 0);
    final gap = now.subtract(span).difference(last);
    if (gap > sittingGap || dateKey(last) != dateKey(now)) _streakBox.put('sittingAyahs', <String>[]);
    _streakBox.put('sittingAt', now.millisecondsSinceEpoch);
  }

  /// Adds [key] to the current sitting; false if it is already in it.
  /// Synchronous (Hive updates its in-memory value at once), so two callers
  /// racing for the same ayah can't both win.
  bool _claimInSitting(String key, DateTime now) {
    _touchSitting(now);
    final read = List<String>.from(_streakBox.get('sittingAyahs') as List? ?? const []);
    if (read.contains(key)) return false;
    _streakBox.put('sittingAyahs', read..add(key));
    return true;
  }

  /// Call whenever the user reads an ayah (i.e. a reading-screen visit pages
  /// past it, or dwells on it long enough - see [QuranRepository.hasanatForAyah]
  /// for [hasanat]). An ayah counts once per sitting, wherever in the app it
  /// is read; coming back to it in a later sitting earns it again, since
  /// hasanat is a reward for reciting rather than a one-time badge.
  ///
  /// Returns whether it counted.
  Future<bool> recordAyahRead(int surahNumber, int ayahNumber, int hasanat, {DateTime? now}) async {
    now ??= DateTime.now();
    if (!_claimInSitting('$surahNumber:$ayahNumber', now)) return false;
    final today = dateOnly(now);
    final todayCount = (_dailyLogsBox.get(dateKey(today)) as int? ?? 0) + 1;
    await _dailyLogsBox.put(dateKey(today), todayCount);

    final todayHasanat = (_dailyHasanatBox.get(dateKey(today)) as int? ?? 0) + hasanat;
    await _dailyHasanatBox.put(dateKey(today), todayHasanat);
    await _streakBox.put('totalHasanat', totalHasanat() + hasanat);

    final lastProcessed = getLastProcessedDate();
    if (lastProcessed.isBefore(today)) {
      final updated = reconcile(
        state: getState(),
        lastProcessedDate: lastProcessed,
        today: today,
        wasReadOnDate: _wasReadOn,
      );
      await _saveState(updated);
      await _saveLastProcessedDate(today);
    }
    return true;
  }

  /// Full day-by-day maps for [BackupService] to push - see [restoreFrom]
  /// for the other direction.
  Map<String, int> allDailyLogs() => Map<String, int>.from(_dailyLogsBox.toMap());
  Map<String, int> allDailyHasanat() => Map<String, int>.from(_dailyHasanatBox.toMap());
  Map<String, int> allDailyReadingSeconds() => Map<String, int>.from(_dailyReadingSecondsBox.toMap());

  /// Overwrites this device's streak/hasanat/reading-time state with a
  /// restored backup - only called from [BackupService]'s restore flow,
  /// only after the user has explicitly confirmed (see BackupScreen). Every
  /// box this touches is fully replaced, not merged: two independent
  /// reading histories can't be meaningfully combined, so restoring means
  /// picking the backup over whatever (if anything) is on this device.
  Future<void> restoreFrom({
    required StreakState state,
    required int longestStreak,
    required int totalHasanat,
    required int totalReadingSeconds,
    required Map<String, int> dailyLogs,
    required Map<String, int> dailyHasanat,
    required Map<String, int> dailyReadingSeconds,
  }) async {
    await _saveState(state);
    await _streakBox.put('longestStreak', longestStreak);
    await _streakBox.put('totalHasanat', totalHasanat);
    await _streakBox.put('totalReadingSeconds', totalReadingSeconds);
    await _dailyLogsBox.clear();
    await _dailyLogsBox.putAll(dailyLogs);
    await _dailyHasanatBox.clear();
    await _dailyHasanatBox.putAll(dailyHasanat);
    await _dailyReadingSecondsBox.clear();
    await _dailyReadingSecondsBox.putAll(dailyReadingSeconds);
    // Reconciling forward from the backup's own last-read date (not this
    // device's clock) means a gap between "last read on the old device" and
    // "restored on this one" is treated as an ordinary missed-days gap, the
    // same grace/reset logic that already handles any offline stretch.
    final lastReadDate = dailyLogs.keys.isEmpty
        ? dateOnly(DateTime.now()).subtract(const Duration(days: 1))
        : DateTime.parse((dailyLogs.keys.toList()..sort()).last);
    await _saveLastProcessedDate(lastReadDate);
  }

  /// The earliest date anything was ever logged as read, or null if nothing
  /// has been read yet - the calendar uses this so it never marks a day
  /// before the app was even in use as "missed".
  DateTime? earliestLoggedDate() {
    DateTime? earliest;
    for (final key in _dailyLogsBox.keys) {
      final date = DateTime.parse(key as String);
      if (earliest == null || date.isBefore(earliest)) earliest = date;
    }
    return earliest;
  }

  Map<DateTime, DayOutcome> dayOutcomes({required DateTime start, required DateTime end}) =>
      classifyDays(start: start, end: end, wasReadOnDate: _wasReadOn);

  int ayahsReadOn(DateTime date) => _dailyLogsBox.get(dateKey(date)) as int? ?? 0;

  int ayahsReadToday() => ayahsReadOn(DateTime.now());

  int ayahsReadThisWeek() {
    var total = 0;
    final today = dateOnly(DateTime.now());
    for (var i = 0; i < 7; i++) {
      total += ayahsReadOn(today.subtract(Duration(days: i)));
    }
    return total;
  }

  int totalAyahsRead() {
    var total = 0;
    for (final value in _dailyLogsBox.values) {
      total += value as int;
    }
    return total;
  }

  /// Total time ever spent on the reading screen, across all sessions and
  /// app restarts. Never resets.
  int getTotalReadingSeconds() => _streakBox.get('totalReadingSeconds') as int? ?? 0;

  Future<void> addReadingSeconds(int seconds) async {
    _touchSitting(DateTime.now(), Duration(seconds: seconds));
    // Today's figure first: the reading timer reads it back straight away.
    final today = dateKey(DateTime.now());
    final todaySeconds = (_dailyReadingSecondsBox.get(today) as int? ?? 0) + seconds;
    await _dailyReadingSecondsBox.put(today, todaySeconds);
    await _streakBox.put('totalReadingSeconds', getTotalReadingSeconds() + seconds);
    final now = DateTime.now();
    final hours = readingSecondsByHour(now);
    hours[now.hour] += seconds;
    await _readingHoursBox.put(dateKey(now), hours);
  }

  /// Seconds read in each of the 24 hours of [date]. Kept on this device only.
  List<int> readingSecondsByHour(DateTime date) =>
      List<int>.from(_readingHoursBox.get(dateKey(date)) as List? ?? List.filled(24, 0));

  /// The hour this reader most often reads in, judged by how many of the last
  /// three weeks' days include it (total time breaks a tie). Null until there
  /// are three days to go on.
  int? usualReadingHour({DateTime? now}) {
    now ??= DateTime.now();
    final days = List.filled(24, 0);
    final total = List.filled(24, 0);
    var known = 0;
    for (var i = 1; i <= 21; i++) {
      final hours = readingSecondsByHour(DateTime(now.year, now.month, now.day - i));
      if (hours.every((s) => s == 0)) continue;
      known++;
      for (var h = 0; h < 24; h++) {
        if (hours[h] >= 30) days[h]++;
        total[h] += hours[h];
      }
    }
    if (known < 3) return null;
    var best = 0;
    for (var h = 1; h < 24; h++) {
      if (days[h] > days[best] || (days[h] == days[best] && total[h] > total[best])) best = h;
    }
    return best;
  }

  int readingSecondsOn(DateTime date) => _dailyReadingSecondsBox.get(dateKey(date)) as int? ?? 0;

  int readingSecondsToday() => readingSecondsOn(DateTime.now());

  int readingSecondsThisWeek() {
    var total = 0;
    final today = dateOnly(DateTime.now());
    for (var i = 0; i < 7; i++) {
      total += readingSecondsOn(today.subtract(Duration(days: i)));
    }
    return total;
  }

  int hasanatOn(DateTime date) => _dailyHasanatBox.get(dateKey(date)) as int? ?? 0;

  int hasanatToday() => hasanatOn(DateTime.now());

  int hasanatThisWeek() {
    var total = 0;
    final today = dateOnly(DateTime.now());
    for (var i = 0; i < 7; i++) {
      total += hasanatOn(today.subtract(Duration(days: i)));
    }
    return total;
  }

  int totalHasanat() => _streakBox.get('totalHasanat') as int? ?? 0;

  /// Number of times a reading screen has been opened. Counted at session
  /// start rather than on "I'm done", since many sessions end by just
  /// navigating away.
  int getSessionCount() => _streakBox.get('sessionCount') as int? ?? 0;

  Future<void> recordSessionStarted() => _streakBox.put('sessionCount', getSessionCount() + 1);
}
