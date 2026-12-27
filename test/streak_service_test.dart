import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:wird/services/hive_service.dart';
import 'package:wird/services/streak_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('wird_test');
    Hive.init(tempDir.path);
    await Hive.openBox(HiveBoxes.streak);
    await Hive.openBox(HiveBoxes.dailyLogs);
    await Hive.openBox(HiveBoxes.dailyHasanat);
    await Hive.openBox(HiveBoxes.readingHours);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    tempDir.deleteSync(recursive: true);
  });

  test('first ever read on a fresh install advances the streak to 1, not 0', () async {
    final service = StreakService();
    await service.recordAyahRead(1, 1, 10);
    expect(service.getState().currentStreak, 1);
  });

  test('reading multiple times on the first day only counts the streak once', () async {
    final service = StreakService();
    await service.recordAyahRead(1, 1, 10);
    await service.recordAyahRead(1, 2, 10);
    await service.recordAyahRead(1, 3, 10);

    expect(service.getState().currentStreak, 1);
    expect(service.ayahsReadToday(), 3);
  });

  test('reconcileToYesterday on a brand-new install does not touch the streak', () async {
    final service = StreakService();
    await service.reconcileToYesterday();
    expect(service.getState().currentStreak, 0);

    await service.recordAyahRead(1, 1, 10);
    expect(service.getState().currentStreak, 1, reason: 'today should still be countable after reconciling');
  });

  test('an ayah counts once per sitting, and again after going away', () async {
    final service = StreakService();
    final t = DateTime(2026, 5, 4, 12);
    expect(await service.recordAyahRead(112, 1, 10, now: t), isTrue);
    expect(await service.recordAyahRead(112, 1, 10, now: t.add(const Duration(minutes: 1))), isFalse);
    // A second service is what reopening the app gives you.
    expect(await StreakService().recordAyahRead(112, 1, 10, now: t.add(const Duration(minutes: 5))), isFalse);
    expect(service.ayahsReadOn(t), 1);
    expect(service.totalHasanat(), 10);
    expect(await service.recordAyahRead(112, 1, 10, now: t.add(const Duration(minutes: 20))), isTrue);
    expect(service.ayahsReadOn(t), 2);
  });

  test('the same ayah just after midnight counts for the new day', () async {
    final service = StreakService();
    final late = DateTime(2026, 5, 4, 23, 59);
    await service.recordAyahRead(112, 1, 10, now: late);
    expect(await service.recordAyahRead(112, 1, 10, now: late.add(const Duration(minutes: 2))), isTrue);
  });

  test('the usual reading hour is the one most days share, once there are three', () async {
    final service = StreakService();
    final now = DateTime(2026, 5, 20, 9);
    Future<void> read(int daysAgo, Map<int, int> byHour) => Hive.box(HiveBoxes.readingHours).put(
        dateKey(DateTime(2026, 5, 20 - daysAgo)), [for (var h = 0; h < 24; h++) byHour[h] ?? 0]);
    await read(1, {6: 120});
    await read(2, {6: 120, 21: 5000});
    expect(service.usualReadingHour(now: now), isNull);
    await read(3, {6: 90});
    expect(service.usualReadingHour(now: now), 6);
  });
}
