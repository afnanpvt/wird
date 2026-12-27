import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import '../models/quran_script.dart';
import '../models/translation_language.dart';
import 'app_state.dart';
import 'host_channel.dart';
import 'streak_service.dart' show dateKey;

/// Prepares what the Android home screen widgets show (HomeWidgets.kt draws
/// them). The next two weeks of verses are written ahead, each with its
/// Arabic as a picture so it appears in the reader's own script and font.
class HomeWidgets {
  static const _daysAhead = 14;

  static bool _busy = false;
  static bool _again = false;

  /// Brings the widgets up to date. Calls that arrive during an update are
  /// folded into one more pass.
  static Future<void> update(AppState appState) async {
    if (!Platform.isAndroid) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await write(appState, Directory('${(await getApplicationSupportDirectory()).path}/widget'), DateTime.now());
        await HostChannel.refreshWidgets();
      } while (_again);
    } catch (e) {
      debugPrint('Widgets not updated: $e');
    } finally {
      _busy = false;
    }
  }

  @visibleForTesting
  static Future<void> write(AppState appState, Directory dir, DateTime now) async {
    await dir.create(recursive: true);
    final file = File('${dir.path}/state.json');
    Map<String, dynamic> old = const {};
    try {
      old = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      // First run, or a file cut short: start again.
    }

    // Everything the verses depend on. While it holds, only the streak moves.
    final versesFor = [
      dateKey(now),
      appState.quranScript.name,
      appState.translationLanguage.name,
      appState.useSimpleTranslation,
    ].join('|');
    final verses = old['versesFor'] == versesFor ? old['verses'] : await _writeVerses(appState, dir, now);

    final streak = appState.streakState;
    final lastRead = [for (var i = 0; i < 14; i++) DateTime(now.year, now.month, now.day - i)].where(appState.wasReadOnDate).toList();
    final last = lastRead.firstOrNull;
    final state = {
      'versesFor': versesFor,
      'verses': verses,
      'streak': streak.currentStreak,
      // One missed day is forgiven when grace is in hand (streak_engine.dart).
      'streakStandsUntil': last == null ? '' : dateKey(DateTime(last.year, last.month, last.day + (streak.graceAvailable ? 2 : 1))),
      'read': [for (final d in lastRead) dateKey(d)],
    };
    // Swapped in whole, so a widget never reads half a file.
    final next = File('${file.path}.new');
    await next.writeAsString(jsonEncode(state), flush: true);
    await next.rename(file.path);
  }

  static Future<Map<String, dynamic>> _writeVerses(AppState appState, Directory dir, DateTime now) async {
    final verses = <String, dynamic>{};
    for (var i = 0; i < _daysAhead; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      final ayah = appState.quran.verseOfTheDay(day);
      final key = dateKey(day);
      await File('${dir.path}/$key.png').writeAsBytes(await drawArabic(ayah.arabicText, appState.quranScript.fontFamily));
      verses[key] = {
        'surah': ayah.surahNumber,
        'ayah': ayah.ayahNumber,
        'arabic': ayah.arabicText,
        'text': !appState.translationLanguage.isEnglish
            ? ayah.urduText
            : appState.useSimpleTranslation
                ? ayah.simpleEnglishText
                : ayah.englishText,
        'ref': '${appState.quran.surahByNumber(ayah.surahNumber).name} ${ayah.surahNumber}:${ayah.ayahNumber}',
      };
    }
    await for (final f in dir.list()) {
      final name = f.uri.pathSegments.last;
      if (name.endsWith('.png') && !verses.containsKey(name.replaceAll('.png', ''))) await f.delete();
    }
    return verses;
  }

  /// The Arabic in white on nothing, trimmed to the words so short verses
  /// can be shown larger. Long ones stop after four lines, as on Home.
  @visibleForTesting
  static Future<Uint8List> drawArabic(String text, String fontFamily) async {
    const width = 900.0;
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: fontFamily, fontSize: 56, height: 1.9, color: const Color(0xFFFFFFFF))),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
      maxLines: 4,
      ellipsis: '\u2026',
    )..layout(minWidth: width, maxWidth: width);
    final longest = painter.computeLineMetrics().map((l) => l.width).fold(0.0, max);
    final w = min(width, max(longest + 24, 420)).ceil();
    final h = painter.height.ceil();
    final recorder = ui.PictureRecorder();
    painter.paint(ui.Canvas(recorder), Offset((w - width) / 2, 0));
    painter.dispose();
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    picture.dispose();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return png!.buffer.asUint8List();
  }
}
