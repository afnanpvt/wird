import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:timezone/timezone.dart' as tz;

import 'settings_service.dart';
import 'streak_service.dart';

/// When reminders arrive: around the hour the reader usually reads, at each
/// prayer, or at one time they picked.
enum ReminderMode { smart, prayer, custom }

/// Quran reminders, scheduled a week ahead as local notifications.
///
/// Prayer times are computed on-device from a one-time coarse location (adhan_dart,
/// no network), so they arrive on the prayer itself wherever the reader is. The
/// copy deliberately never mentions the time of day, since a notification
/// can land a little late under battery saver.
///
/// Today's remaining reminders are dropped the moment you read something
/// ([onReadToday]), so nobody gets nagged after they've already read.
class ReminderService {
  static const _channelId = 'com.afnan.wird.channel.reminders';
  static const _horizonDays = 7;
  static const _idBase = 7100000;
  static const _prayers = [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha];

  // Generalized on purpose: no "morning"/"tonight"/"before bed" - any of
  // these has to read fine whenever it actually shows up.
  static const _titles = [
    'Quick pause? 🌙',
    'Got a sec? 📖',
    'Main character moment',
    'Streak check 🔥',
    'Two minutes, that is it',
    'Psst, your Quran is open',
    'Tiny habit, big glow-up',
    'No pressure, just ayahs',
  ];

  static const _bodies = [
    'your Quran is right there. a few ayahs, then back to scrolling.',
    "small streak maintenance. one page and you're done 🔥",
    'the main character reads Quran. no pressure, just a few ayahs.',
    'two minutes. your future self is clapping 👏',
    "your wird is calling. low effort, high reward.",
    'keep it alive, even with one ayah.',
    'a little Quran goes a long way ✨',
    'No cap, this is the BEST use of the next two minutes.',
  ];

  static bool _askedThisSession = false;

  /// Android 13+ hides a media player's lock-screen/notification controls
  /// until notifications are allowed, so playback asks (once per launch -
  /// the OS itself stops showing the prompt after repeated denials).
  static Future<void> ensureNotificationPermission() async {
    if (_askedThisSession) return;
    _askedThisSession = true;
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('drawable/ic_launcher_foreground'),
        ),
      );
      final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (await android?.areNotificationsEnabled() == false) await android?.requestNotificationsPermission();
    } catch (_) {}
  }

  final _plugin = FlutterLocalNotificationsPlugin();
  final _settings = SettingsService();
  final _streak = StreakService();

  bool get enabled => _settings.getRemindersEnabled();

  ReminderMode get mode => ReminderMode.values.byName(_settings.getReminderMode());

  int get customMinutes => _settings.getReminderMinutes();

  /// Minutes after midnight for smart time, and whether it comes from this
  /// reader's own habit yet.
  ({int minutes, bool learned}) smartTime() {
    final hour = _streak.usualReadingHour();
    return (minutes: (hour ?? 20) * 60, learned: hour != null);
  }

  Future<void> _init() => _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('drawable/ic_launcher_foreground'),
        ),
      );

  /// Asks for notification permission (and coarse location, for prayer times)
  /// and schedules. Returns false, leaving things as they were, if something
  /// it needs is refused or no location can be found.
  Future<bool> enable(ReminderMode mode, {int? customMinutes}) async {
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (await android?.requestNotificationsPermission() == false) return false;
    if (mode == ReminderMode.prayer && !await _refreshLocation()) return false;
    await android?.requestExactAlarmsPermission();
    await _settings.saveReminderMode(mode.name);
    if (customMinutes != null) await _settings.saveReminderMinutes(customMinutes);
    await _settings.saveRemindersEnabled(true);
    await reschedule();
    return true;
  }

  Future<void> disable() async {
    await _settings.saveRemindersEnabled(false);
    await _init();
    await _cancelAll();
  }

  Future<bool> _refreshLocation() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        return _settings.getReminderCoords() != null;
      }
      final position = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
          );
      await _settings.saveReminderCoords(position.latitude, position.longitude);
      return true;
    } catch (_) {
      // Location off / timed out: fall back to the last place we knew.
      return _settings.getReminderCoords() != null;
    }
  }

  Future<void> _cancelAll() async {
    for (var i = 0; i < _horizonDays * 10; i++) {
      await _plugin.cancel(id: _idBase + i);
    }
  }

  /// The moments to remind on [day], in order.
  List<DateTime> _timesOn(DateTime day) {
    if (mode != ReminderMode.prayer) {
      final minutes = mode == ReminderMode.smart ? smartTime().minutes : customMinutes;
      return [DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60)];
    }
    final coords = _settings.getReminderCoords();
    if (coords == null) return const [];
    final times = PrayerTimes(
      coordinates: Coordinates(coords.$1, coords.$2),
      date: DateTime.utc(day.year, day.month, day.day, 12),
      calculationParameters: CalculationMethodParameters.muslimWorldLeague(),
    );
    return [for (final prayer in _prayers) times.timeForPrayer(prayer)];
  }

  /// Rebuilds the next week of reminders. Safe to call as often as needed
  /// (app start, resume, after the first read of the day).
  Future<void> reschedule() async {
    if (!enabled) return;
    try {
      await _init();
      await _cancelAll();

      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final exact = await android?.canScheduleExactNotifications() ?? false;
      final mode = exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;

      final now = DateTime.now();
      final readToday = _streak.ayahsReadToday() > 0;

      for (var day = 0; day < _horizonDays; day++) {
        for (final (p, at) in _timesOn(DateTime(now.year, now.month, now.day + day)).indexed) {
          if (!at.isAfter(now)) continue;
          // Already read today: no more reminders until tomorrow.
          if (readToday && day == 0) continue;
          final id = _idBase + day * 10 + p;
          await _plugin.zonedSchedule(
            id: id,
            scheduledDate: tz.TZDateTime.from(at, tz.UTC),
            title: _titles[(id ~/ 3) % _titles.length],
            body: _bodies[id % _bodies.length],
            androidScheduleMode: mode,
            notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                _channelId,
                'Reading reminders',
                channelDescription: 'A nudge to read Quran at the time you chose',
                importance: Importance.high,
                priority: Priority.high,
              ),
            ),
          );
        }
      }
    } catch (_) {
      // Reminders are a convenience: never let a scheduling failure
      // reach the reading flow.
    }
  }

  String? _clearedFor;

  /// Call after any ayah is recorded - drops today's remaining reminders
  /// once per day, and is a cheap no-op after that.
  Future<void> onReadToday() async {
    final today = dateKey(DateTime.now());
    if (_clearedFor == today || !enabled) return;
    _clearedFor = today;
    await reschedule();
  }
}
