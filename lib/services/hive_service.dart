import 'package:hive_flutter/hive_flutter.dart';

class HiveBoxes {
  static const progress = 'progress';
  static const streak = 'streak';
  static const dailyLogs = 'dailyLogs';
  static const dailyReadingSeconds = 'dailyReadingSeconds';
  static const settings = 'settings';
  static const favoriteAyahs = 'favoriteAyahs';
  static const bookmarks = 'bookmarks';
  static const dailyHasanat = 'dailyHasanat';
  static const readingHours = 'readingHours';
  static const friendNudgeThrottle = 'friendNudgeThrottle';

  static const all = [
    progress,
    streak,
    dailyLogs,
    dailyReadingSeconds,
    settings,
    favoriteAyahs,
    bookmarks,
    dailyHasanat,
    readingHours,
    friendNudgeThrottle,
  ];
}

Future<void> initHive() async {
  await Hive.initFlutter();
  for (final box in HiveBoxes.all) {
    await Hive.openBox(box);
  }
}
