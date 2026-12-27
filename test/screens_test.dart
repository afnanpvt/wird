import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:wird/main.dart';
import 'package:wird/models/avatar_seeds.dart';
import 'package:wird/models/friend_profile.dart';
import 'package:wird/models/scenery.dart';
import 'package:wird/models/translation_language.dart';
import 'package:wird/screens/alerts_screen.dart';
import 'package:wird/screens/friends_screen.dart';
import 'package:wird/screens/home_screen.dart';
import 'package:wird/screens/listen_screen.dart';
import 'package:wird/screens/now_playing_screen.dart';
import 'package:wird/screens/reading_screen.dart';
import 'package:wird/services/app_state.dart';
import 'package:wird/services/hive_service.dart';
import 'package:wird/services/home_widgets.dart';
import 'package:wird/services/playback_service.dart';
import 'package:wird/services/streak_service.dart' show dateKey;
import 'package:wird/widgets/friends_circle.dart';
import 'package:wird/widgets/invite_sheet.dart';
import 'package:wird/widgets/sky_scene.dart';
import 'package:wird/widgets/stats_card.dart';

/// Opens the real screens with the real Quran data and fonts on a phone-sized
/// surface; any overflow or build error fails the test. Set SCREEN_SHOTS to a
/// folder to keep a picture of each.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState appState;
  late PlaybackService playback;

  setUpAll(() async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in ['com.ryanheise.just_audio.methods', 'com.ryanheise.audio_session', 'dexterous.com/flutter/local_notifications']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
    final fonts = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in fonts) {
      final loader = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List) {
        loader.addFont(rootBundle.load(a['asset'] as String));
      }
      await loader.load();
    }

    // In memory: real disk writes never finish under the test clock.
    for (final box in HiveBoxes.all) {
      await Hive.openBox(box, bytes: Uint8List(0));
    }
    final now = DateTime.now();
    for (var i = 0; i < 120; i++) {
      if (i % 9 == 5) continue;
      final day = dateKey(DateTime(now.year, now.month, now.day - i));
      final ayahs = 6 + (i * 37) % 31;
      await Hive.box(HiveBoxes.dailyLogs).put(day, ayahs);
      await Hive.box(HiveBoxes.dailyHasanat).put(day, ayahs * 410);
      await Hive.box(HiveBoxes.dailyReadingSeconds).put(day, ayahs * 26);
      await Hive.box(HiveBoxes.readingHours).put(day, [for (var h = 0; h < 24; h++) const {5: 420, 6: 180, 13: 150, 20: 640, 21: 300}[h] ?? 0]);
    }
    await Hive.box(HiveBoxes.settings).putAll({'name': 'Amina', 'avatarSeed': 'a1', 'hasCompletedOnboarding': true});
    appState = AppState();
    await appState.init();
    playback = PlaybackService();
    await SkyScene.preload();
  });

  tearDownAll(Hive.close);

  Future<void> show(WidgetTester tester, Widget screen, {Size size = const Size(412, 892), bool dark = false}) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
    appState.themeMode = dark ? AppThemeMode.dark : AppThemeMode.light;
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: appState), ChangeNotifierProvider.value(value: playback)],
      child: MediaQuery(
        data: MediaQueryData.fromView(tester.view).copyWith(disableAnimations: true),
        child: RepaintBoundary(key: const Key('shot'), child: WirdApp(home: screen)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    final out = Platform.environment['SCREEN_SHOTS'];
    if (out == null) return;
    await tester.runAsync(() async {
      // Asset pictures decode outside the test clock.
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async {
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('reading, in English and in Urdu', (tester) async {
    for (final language in TranslationLanguage.values) {
      appState.translationLanguage = language;
      await show(tester, const ReadingScreen(initialSurahNumber: 94, initialAyahNumber: 5), dark: language == TranslationLanguage.urdu);
      await shoot(tester, 'read_${language.name}');
      await close(tester);
    }
    appState.translationLanguage = TranslationLanguage.english;
  });

  testWidgets('the timer carries on from what was read earlier today', (tester) async {
    final before = appState.readingSecondsToday;
    await show(tester, const ReadingScreen(initialSurahNumber: 94, initialAyahNumber: 5));
    await tester.pump(const Duration(seconds: 12));
    await close(tester);
    final after = appState.readingSecondsToday;
    expect(after, inInclusiveRange(before + 12, before + 15));
    await show(tester, const ReadingScreen(initialSurahNumber: 2, initialAyahNumber: 1));
    final shown = [for (var s = after; s <= after + 2; s++) clockLabel(Duration(seconds: s))];
    expect(find.byWidgetPredicate((w) => w is Text && shown.contains(w.data)), findsOneWidget);
    await close(tester);
  });

  testWidgets('scenery is picked from the timer and kept', (tester) async {
    await show(tester, const ReadingScreen(initialSurahNumber: 94, initialAyahNumber: 5));
    await tester.tap(find.byTooltip('Choose scenery'));
    await tester.pumpAndSettle();
    await tester.runAsync(SkyScene.preload);
    await tester.pumpAndSettle();
    await shoot(tester, 'scenery');
    await tester.scrollUntilVisible(find.text('Northern lights'), 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('Northern lights'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Northern lights'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(appState.scenery, Scenery.aurora);
    expect(Hive.box(HiveBoxes.settings).get('scenery'), 'aurora');
    await shoot(tester, 'scenery_end');
    await tester.scrollUntilVisible(find.text('A new place as you read'), -200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('A new place as you read'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(appState.scenery, isNull);
    await close(tester);
  });

  testWidgets('reading on a small phone', (tester) async {
    await show(tester, const ReadingScreen(initialSurahNumber: 2, initialAyahNumber: 255), size: const Size(360, 640));
    await shoot(tester, 'read_small');
    await close(tester);
  });

  testWidgets('text size changes the ayah while the bar is up', (tester) async {
    await show(tester, const ReadingScreen(initialSurahNumber: 94, initialAyahNumber: 5));
    double arabic() => tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => t.style?.fontFamily == 'QuranNastaleeq')
        .first
        .style!
        .fontSize!;
    final before = arabic();
    await tester.tap(find.byTooltip('Reading options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Text size'));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(tester.getCenter(find.byType(Slider)));
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    expect(arabic(), greaterThan(before), reason: 'before letting go');
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(120), reason: 'the ayah stays in view');
    await shoot(tester, 'text_size');
    await gesture.up();
    await tester.pumpAndSettle();
    await appState.setFontScale(1);
    await close(tester);
  });

  testWidgets('jumping to the start of the juz leaves one reading screen to go back from', (tester) async {
    await show(tester, Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const ReadingScreen(initialSurahNumber: 94, initialAyahNumber: 5),
        )),
        child: const Text('open'),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    await tester.tap(find.textContaining('Juz 30'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('1/40'), findsOneWidget);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('open'), findsOneWidget);
    await close(tester);
  });

  testWidgets('home, light and dark', (tester) async {
    for (final dark in [false, true]) {
      await show(tester, HomeScreen(continueReadingKey: GlobalKey(), profileButtonKey: GlobalKey()), dark: dark, size: const Size(412, 1560));
      await shoot(tester, dark ? 'home_dark' : 'home');
      await close(tester);
    }
  });

  testWidgets('stats for today, the week and all time', (tester) async {
    await show(tester, const Scaffold(body: SafeArea(child: Padding(padding: EdgeInsets.all(24), child: StatsCard()))), size: const Size(412, 420));
    await shoot(tester, 'stats_today');
    for (final tab in ['Week', 'All time']) {
      await tester.tap(find.text(tab));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await shoot(tester, 'stats_${tab.split(' ').first.toLowerCase()}');
    }
    await close(tester);
  });

  testWidgets('the player keeps the ayah being recited in view', (tester) async {
    SurahPlaybackState at(int i) => SurahPlaybackState(
        surahNumber: 2, surahName: 'The Cow', reciterName: 'Mishary Alafasy', ayahCount: 286, currentAyahIndex: i, status: SurahPlaybackStatus.playing);
    playback.surahState = at(1);
    await show(tester, const NowPlayingScreen());
    await shoot(tester, 'player');
    for (final i in [2, 200, 285]) {
      playback.surahState = at(i);
      playback.setSleep();
      for (var n = 0; n < 4; n++) {
        await tester.pump(const Duration(milliseconds: 600));
      }
      final top = tester.getTopLeft(find.textContaining(appState.quran.ayahsForSurah(2)[i].arabicText)).dy;
      expect(top, inInclusiveRange(100, 420), reason: 'ayah ${i + 1}');
    }
    playback.surahState = SurahPlaybackState.idle;
    await close(tester);
  });

  testWidgets('listen', (tester) async {
    await appState.saveListeningPoint(18, 9);
    await show(tester, const ListenScreen());
    expect(find.text('Continue listening'), findsOneWidget);
    await shoot(tester, 'listen');
    await close(tester);
  });

  testWidgets('friends: the circle, the first invite and the invite sheet', (tester) async {
    CircleMember person(String name, {bool read = false, bool self = false, int seed = 0}) => CircleMember(
        uid: name, displayName: name, avatarSeed: avatarSeeds[seed % avatarSeeds.length], streak: 12, ayahsThisWeek: 84, hasanatThisWeek: 30200, isSelf: self, readToday: read);
    final me = person('Amina', self: true, read: true);
    final names = ['Yusuf', 'Maryam', 'Abdurrahman', 'Hana', 'Bilal', 'Sara', 'Omar', 'Layla', 'Zayd', 'Noor'];
    Widget page(Widget child) => Scaffold(body: SafeArea(child: ListView(padding: const EdgeInsets.all(24), children: [child])));
    for (final n in [1, 5, 6, 10]) {
      await show(
        tester,
        page(FriendsCircle(me: me, friends: [for (var i = 0; i < n; i++) person(names[i], read: i.isEven, seed: i + 1)], onRemove: (_) {})),
        size: const Size(360, 640),
      );
      await tester.tap(find.text(names[n - 1]));
      await tester.pumpAndSettle();
      expect(find.text('day streak'), findsOneWidget);
      if (n == 1) await shoot(tester, 'friend');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      await shoot(tester, 'circle_$n');
      await close(tester);
    }
    await show(tester, page(FirstInvite(me: me, onInvite: () {})));
    await shoot(tester, 'first_invite');
    await close(tester);
    await show(tester, Scaffold(body: Align(alignment: Alignment.bottomCenter, child: InviteSheet(me: me, friendCode: 'WIRD-7F3K2'))));
    await shoot(tester, 'invite');
    await close(tester);
  });

  test('an invite is understood however it is pasted', () {
    for (final text in ['wird-7f3k2', ' 7F3K2 ', 'Read Quran with me on wird: ${inviteLink('WIRD-7F3K2')}']) {
      expect(friendCodeIn(text), 'WIRD-7F3K2');
    }
    for (final text in ['', 'hello there', 'WIRD-7F3K2XX', '../7F3K2']) {
      expect(friendCodeIn(text), isNull);
    }
  });

  testWidgets('the phone widgets get two weeks of verses and a streak that expires', (tester) async {
    await tester.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('wird_widget');
      final now = DateTime.now();
      await HomeWidgets.write(appState, dir, now);
      await HomeWidgets.write(appState, dir, now);
      final state = jsonDecode(File('${dir.path}/state.json').readAsStringSync()) as Map<String, dynamic>;
      expect((state['verses'] as Map).length, 14);
      expect(dir.listSync().whereType<File>().where((f) => f.path.endsWith('.png')), hasLength(14));
      expect(state['streakStandsUntil'], dateKey(DateTime(now.year, now.month, now.day + 1)));
      expect(state['read'], contains(dateKey(now)));
      final out = Platform.environment['SCREEN_SHOTS'];
      if (out != null) {
        for (final (i, f) in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.png')).indexed) {
          f.copySync('$out/arabic_$i.png');
        }
      }
      dir.deleteSync(recursive: true);
    });
  });

  testWidgets('alerts', (tester) async {
    await show(tester, const AlertsScreen());
    await shoot(tester, 'alerts');
    await close(tester);
  });
}
