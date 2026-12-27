import 'dart:async';
import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/ayah.dart';
import '../models/bookmark.dart';
import '../models/juz_progress.dart';
import '../models/quran_script.dart';
import '../models/reciter.dart';
import '../models/translation_language.dart';
import '../services/app_state.dart';
import '../services/playback_service.dart';
import '../widgets/completion_dialog.dart';
import '../widgets/quick_page_physics.dart';
import '../widgets/sky_scene.dart';
import '../widgets/translation_text.dart';

/// Surahs that traditionally omit the opening Bismillah (only At-Tawbah).
const _surahsWithoutBismillah = {9};

/// Strips the trailing ayah-end ornament from an ayah's text.
///
/// In the bundled Indo-Pak text each ayah ends with U+06DF (the ayah-end
/// circle), optionally a waqf/pause mark, then a Private-Use codepoint in the
/// U+F5xx range that draws the ayah *number* inside the circle. That's correct
/// on a real ayah, but the Bismillah shown at the head of a surah is not ayah 1
/// of that surah (except in Al-Fatiha, where it genuinely is), so reusing 1:1
/// verbatim would stamp a "1" ornament on every surah opener.
String _withoutAyahEndOrnament(String text) {
  final i = text.lastIndexOf('۟');
  if (i == -1) return text;
  return text.substring(0, i).trimRight();
}

/// What a reading session has added up to so far, handed from one surah's
/// screen to the next so the timer and the summary cover the whole sitting.
typedef ReadingSoFar = ({Duration elapsed, int ayahs, int hasanat});

class ReadingScreen extends StatefulWidget {
  final int initialSurahNumber;
  final int initialAyahNumber;

  /// Whether reading here should auto-advance the home screen's default
  /// bookmark. True for the normal continuous-reading flow; false for
  /// one-off jumps (Browse, Juz, verse of the day, a saved verse) so they
  /// don't clobber real progress.
  final bool updatesContinuePoint;

  /// Which bookmark (default or otherwise) this session should auto-advance
  /// as the reader pages through. Set this directly when opening a specific
  /// named bookmark - e.g. from the bookmarks list - so reading forward from
  /// it moves *that* bookmark, not just the default. Leave null and use
  /// [updatesContinuePoint] for every other entry point; that resolves to the
  /// default bookmark's id, or no tracking at all.
  final String? trackingBookmarkId;

  /// Optional position change callback.
  final void Function(int surahNumber, int ayahNumber)? onPositionChanged;

  /// Set when this screen carries on a session from a previous surah.
  final ReadingSoFar? soFar;

  const ReadingScreen({
    super.key,
    required this.initialSurahNumber,
    required this.initialAyahNumber,
    this.updatesContinuePoint = true,
    this.trackingBookmarkId,
    this.onPositionChanged,
    this.soFar,
  });

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> with WidgetsBindingObserver, RouteAware {
  late final List<Ayah> _ayahs;
  late final bool _hasBismillah;
  late final String _bismillahText;
  late final PageController _pageController;
  late int _currentIndex;
  String? _trackingBookmarkId;
  late int _lastJuzNumber;
  late int _sessionAyahCount = widget.soFar?.ayahs ?? 0;
  late int _sessionHasanat = widget.soFar?.hasanat ?? 0;
  late final ConfettiController _confettiController;

  /// Time in this session, for the summary at the end.
  late Duration _elapsed = widget.soFar?.elapsed ?? Duration.zero;

  /// Everything read today, shown on the timer. A new day starts from zero.
  ///
  /// Held in a notifier rather than plain state so the once-a-second tick
  /// repaints only the timer. A setState here would rebuild the whole
  /// screen - including the PageView and its Arabic text layout - once every
  /// second, which lands mid-swipe and drops frames.
  late final ValueNotifier<Duration> _today = ValueNotifier(Duration(seconds: _appState.readingSecondsToday));
  Timer? _ticker;

  /// Credits the ayah currently on screen if the reader just sits on it
  /// without ever paging away - restarted on every page change (including
  /// the opening one) and cancelled the moment they page off it, so it only
  /// ever fires for the ayah they're actually still looking at 10s later.
  Timer? _autoCreditTimer;
  static const _autoCreditDelay = Duration(seconds: 10);

  /// Reading time is counted every second but only written to disk every
  /// [_flushEverySeconds] (and on pause/exit). Persisting each tick meant two
  /// Hive writes a second for the entire session.
  static const _flushEverySeconds = 10;
  int _unflushedSeconds = 0;
  late final AppState _appState;
  late final PlaybackService _playback;

  int get _pageCount => _ayahs.length;
  bool get _isTracking => _trackingBookmarkId != null;

  bool get _hasNextSurah => widget.initialSurahNumber < 114;

  /// One extra trailing page past the last ayah - the surah-completion end
  /// card - whenever a next surah exists to slide into. It's what lets a
  /// plain swipe continue where the forward arrow already could, instead of
  /// hitting a wall at the last ayah.
  int get _itemCount => _pageCount + (_hasNextSurah ? 1 : 0);

  /// Guards the celebrate-then-advance sequence (arrow tap from the last
  /// ayah, or landing on the end card by swipe) so double taps and repeated
  /// landings can't queue two pushes of the next surah.
  bool _advancing = false;

  /// The content under every chrome (title, favorite, stats), clamped - when
  /// the reader is parked on the trailing end card there is no current ayah,
  /// and everything should keep describing the last real one.
  Ayah get _currentOrLastContent => _contentAt(min(_currentIndex, _pageCount - 1));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final appState = context.read<AppState>();
    _appState = appState;
    final quran = appState.quran;
    _ayahs = quran.ayahsForSurah(widget.initialSurahNumber);
    _hasBismillah = widget.initialSurahNumber != 1 && !_surahsWithoutBismillah.contains(widget.initialSurahNumber);
    _bismillahText = _withoutAyahEndOrnament(quran.ayahsForSurah(1).first.arabicText);

    _currentIndex = (widget.initialAyahNumber - 1).clamp(0, _ayahs.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    _trackingBookmarkId =
        widget.trackingBookmarkId ?? (widget.updatesContinuePoint ? appState.defaultBookmark.id : null);
    _confettiController = ConfettiController(duration: const Duration(seconds: 2));
    _lastJuzNumber = quran.juzProgressFor(widget.initialSurahNumber, widget.initialAyahNumber).juzNumber;
    // Only moves the bookmark to where this session opened - does NOT
    // credit the opening ayah as read. That happens in _onPageChanged, once
    // the reader has actually paged past it.
    _updateBookmarkPosition(_currentIndex);
    if (widget.soFar == null) context.read<AppState>().recordSessionStarted();
    _startTicker();
    _restartAutoCreditTimer(_currentIndex);

    _playback = context.read<PlaybackService>();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context) as PageRoute<void>);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    routeObserver.unsubscribe(this);
    _ticker?.cancel();
    _autoCreditTimer?.cancel();
    _flushReadingSeconds();
    _pageController.dispose();
    _confettiController.dispose();
    _today.dispose();
    _playback.stopVerse();
    super.dispose();
  }

  /// Another route (e.g. the next surah's reading screen) was pushed on top
  /// of this one. This screen is still alive underneath for back-navigation,
  /// so its ticker must stop or it'd double-count reading time alongside
  /// the new screen's own ticker. Audio has to stop too, or the previous
  /// surah's recitation would keep playing behind the new screen.
  @override
  void didPushNext() {
    _stopTicker();
    _stopAudio();
  }

  @override
  void didPopNext() => _startTicker();

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _elapsed += const Duration(seconds: 1);
      _unflushedSeconds++;
      _today.value = Duration(seconds: _appState.readingSecondsToday + _unflushedSeconds);
      if (_unflushedSeconds >= _flushEverySeconds) _flushReadingSeconds();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
    _flushReadingSeconds();
  }

  void _flushReadingSeconds() {
    if (_unflushedSeconds == 0) return;
    // Uses the reference captured in initState rather than a context lookup,
    // so this is still safe to call while the screen is being disposed.
    _appState.addReadingSeconds(_unflushedSeconds);
    _unflushedSeconds = 0;
  }

  bool _showsBismillah(int index) => _hasBismillah && index == 0;

  Ayah _contentAt(int index) => _ayahs[index];

  int _ayahNumberForDisplay(int index) => index + 1;

  int _pageIndexForAyah(int ayahNumber) => ayahNumber - 1;

  void _goToAyah(int ayahNumber) {
    _pageController.animateToPage(
      _pageIndexForAyah(ayahNumber),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _showReadingOptionsSheet() async {
    final currentAyah = _ayahNumberForDisplay(_currentIndex).clamp(1, _ayahs.length);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _ReadingOptionsSheet(
        totalAyahs: _ayahs.length,
        initialAyah: currentAyah,
        onGo: (ayahNumber) {
          Navigator.of(sheetContext).pop();
          _goToAyah(ayahNumber);
        },
        onTextSize: () {
          Navigator.of(sheetContext).pop();
          _showTextSizeBar();
        },
      ),
    );
  }

  /// A slim bar along the bottom with nothing dimmed behind it, so the ayah
  /// itself is the preview while the slider moves.
  Future<void> _showTextSizeBar() => showModalBottomSheet<void>(
        context: context,
        barrierColor: Colors.transparent,
        elevation: 0,
        builder: (_) => const _TextSizeBar(),
      );

  /// Moves the tracked bookmark to wherever the reader currently is - this
  /// is just "where to resume from", not a claim they've read this ayah, so
  /// it runs on arrival at every ayah including the very first one.
  void _updateBookmarkPosition(int index) {
    if (index >= _pageCount) return;
    final content = _contentAt(index);
    if (_trackingBookmarkId != null) {
      context.read<AppState>().updateBookmarkPosition(_trackingBookmarkId!, content.surahNumber, content.ayahNumber);
    }
    widget.onPositionChanged?.call(content.surahNumber, content.ayahNumber);
  }

  /// Credits an ayah as read - streak, hasanat, the lot. Reached either by
  /// paging past it (see [_onPageChanged]) or, if the reader just sits on it,
  /// by [_restartAutoCreditTimer]'s dwell timer. Whichever gets there first,
  /// [AppState.recordAyahRead] counts an ayah once per sitting, and the
  /// session's own numbers follow what it says.
  Future<void> _creditAyahRead(int index) async {
    final content = _contentAt(index);
    if (!await _appState.recordAyahRead(content.surahNumber, content.ayahNumber)) return;
    _sessionHasanat += _appState.quran.hasanatForAyah(content.surahNumber, content.ayahNumber);
    _sessionAyahCount++;
    if (mounted) setState(() {});
  }

  /// Restarts the dwell timer for whichever ayah is now on screen. If the
  /// reader is still sitting on it 10s later - never having paged away, so
  /// the page-past path in [_onPageChanged] never ran for it - this credits
  /// it instead.
  void _restartAutoCreditTimer(int index) {
    _autoCreditTimer?.cancel();
    if (index >= _pageCount) return;
    _autoCreditTimer = Timer(_autoCreditDelay, () {
      if (!mounted || _currentIndex != index) return;
      _creditAyahRead(index);
    });
  }

  void _stopAudio() => _playback.stopVerse();

  /// Tapping the verse that's currently loading or playing stops it -
  /// there's no pause/resume, just play-this-one-verse-or-don't, matching
  /// the confirmed scope (single verse, no auto-continue). Tapping any other
  /// verse stops whatever was playing and starts the new one from the top.
  /// Delegates to [PlaybackService], which is also used for continuous
  /// Surah playback elsewhere in the app - the two are mutually exclusive.
  Future<void> _toggleVerseAudio(Ayah ayah) async {
    final appState = context.read<AppState>();
    await _playback.playVerse(
      surahNumber: ayah.surahNumber,
      ayahNumber: ayah.ayahNumber,
      url: appState.reciter.audioUrlFor(ayah.surahNumber, ayah.ayahNumber),
      surahName: appState.quran.surahByNumber(ayah.surahNumber).englishName,
    );
    if (!mounted) return;
    final state = _playback.verseState.value;
    if (state.isFor(ayah.surahNumber, ayah.ayahNumber) && state.status == VerseAudioStatus.error) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't play audio - check your connection")),
      );
    }
  }

  Future<void> _showSaveBookmarkSheet() async {
    final appState = context.read<AppState>();
    final content = _currentOrLastContent;
    final surah = appState.quran.surahByNumber(content.surahNumber);
    final resultId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _SaveBookmarkSheet(
        existingBookmarks: appState.bookmarks,
        surahNumber: content.surahNumber,
        ayahNumber: content.ayahNumber,
        positionLabel: '${surah.englishName}, ayah ${content.ayahNumber}',
      ),
    );
    if (resultId != null && mounted) {
      setState(() => _trackingBookmarkId = resultId);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only a real backgrounding (home button, app switch) pauses the timer —
    // never counted while the app isn't actually in front of the user.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _stopTicker();
      _stopAudio();
      if (_trackingBookmarkId != null || widget.onPositionChanged != null) {
        final content = _currentOrLastContent;
        if (_trackingBookmarkId != null) {
          context.read<AppState>().updateBookmarkPosition(_trackingBookmarkId!, content.surahNumber, content.ayahNumber);
        }
        widget.onPositionChanged?.call(content.surahNumber, content.ayahNumber);
      }
    } else if (state == AppLifecycleState.resumed) {
      if ((ModalRoute.of(context) as PageRoute<void>?)?.isCurrent ?? false) {
        _startTicker();
      }
    }
  }

  void _onPageChanged(int index) {
    // Paging away from an ayah - forward or back - is what demonstrates the
    // reader actually moved through it, so that's the one that gets credit
    // here, not the one just arrived at.
    final leftIndex = _currentIndex;
    final leftWasAyah = leftIndex < _pageCount;
    setState(() => _currentIndex = index);
    _restartAutoCreditTimer(index);
    if (!leftWasAyah) return;
    _creditAyahRead(leftIndex);
    if (index >= _pageCount) {
      // Swiped past the last ayah onto the completion end card: the same
      // celebrate-then-slide-into-the-next-surah moment the forward arrow
      // triggers, just arrived at by swipe. The longer dwell lets the end
      // card and its confetti actually register before the transition.
      _stopAudio();
      HapticFeedback.mediumImpact();
      _celebrateAndAdvance(const Duration(milliseconds: 1400));
      return;
    }
    _updateBookmarkPosition(index);
    // Single-verse playback only (no auto-continue) - moving to a different
    // ayah, however that happens, ends whatever was playing.
    _stopAudio();
    final content = _contentAt(index);
    final juzNumber = context.read<AppState>().quran.juzProgressFor(content.surahNumber, content.ayahNumber).juzNumber;
    if (juzNumber > _lastJuzNumber) {
      _lastJuzNumber = juzNumber;
      HapticFeedback.selectionClick();
      _confettiController.play();
    }
  }

  /// Hands this session to the screen that replaces this one, whose timer
  /// carries on from what is saved.
  ReadingSoFar _handOver() {
    _stopTicker();
    return (elapsed: _elapsed, ayahs: _sessionAyahCount, hasanat: _sessionHasanat);
  }

  void _jumpToJuzStart(int juzNumber) {
    final juz = context.read<AppState>().quran.juzs.firstWhere((j) => j.number == juzNumber);
    final soFar = _handOver();
    // Replaces rather than pushes, like moving into the next surah: Back
    // always leaves reading instead of returning to the page before.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ReadingScreen(
          initialSurahNumber: juz.startSurah,
          initialAyahNumber: juz.startAyah,
          updatesContinuePoint: false,
          soFar: soFar,
        ),
      ),
    );
  }

  /// Confetti burst, a short dwell, then slide into the next surah. Shared by
  /// the forward arrow (tapped on the last ayah) and the swipe-driven end
  /// card, so both entry points feel like the exact same moment. [_advancing]
  /// makes it idempotent against double taps or re-triggering mid-flight.
  ///
  /// Replaces this screen in the stack rather than pushing on top of it -
  /// pushing meant chaining through several surahs piled up one ReadingScreen
  /// per surah, so "I'm done" (a plain pop) landed back on the *previous*
  /// completed surah instead of wherever the chain actually started.
  /// Replacing keeps the stack at exactly one ReadingScreen no matter how
  /// many surahs in a row someone reads through.
  void _celebrateAndAdvance(Duration dwell) {
    if (_advancing || !_hasNextSurah) return;
    _advancing = true;
    _confettiController.play();
    // Let the burst actually be seen before the slide transition covers it.
    Future.delayed(dwell, () async {
      if (!mounted) return;
      final soFar = _handOver();
      await Navigator.of(context).pushReplacement(_surahTransitionRoute(
        ReadingScreen(
          initialSurahNumber: widget.initialSurahNumber + 1,
          initialAyahNumber: 1,
          updatesContinuePoint: _isTracking,
          trackingBookmarkId: _trackingBookmarkId,
          onPositionChanged: widget.onPositionChanged,
          soFar: soFar,
        ),
      ));
    });
  }

  void _goBack() {
    _pageController.previousPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  void _goForward() {
    if (_currentIndex < _pageCount - 1) {
      _pageController.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      return;
    }
    // Already parked on the end card, or an advance is in flight.
    if (_currentIndex >= _pageCount || _advancing) return;
    HapticFeedback.mediumImpact();
    _celebrateAndAdvance(const Duration(milliseconds: 700));
  }

  /// Matches the PageView's own horizontal slide instead of the platform's
  /// default vertical/fade route transition, so moving into a new surah
  /// feels like a continuation of the same swipe rather than a screen change.
  Route<void> _surahTransitionRoute(Widget page) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return SlideTransition(
          position: Tween(begin: const Offset(1, 0), end: Offset.zero)
              .chain(CurveTween(curve: Curves.easeOut))
              .animate(animation),
          child: child,
        );
      },
    );
  }

  Future<void> _toggleFavorite() async {
    final appState = context.read<AppState>();
    final content = _currentOrLastContent;
    await appState.toggleFavorite(content.surahNumber, content.ayahNumber);
    if (mounted) setState(() {});
  }

  Future<void> _finishReading() async {
    // Nothing was actually read this visit (opened and left without ever
    // paging past an ayah) - a "here's what you read" summary would be
    // reporting on a session that didn't happen, even though the numbers
    // inside it (today's running total, etc.) are individually accurate.
    if (_sessionAyahCount == 0) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    await showCompletionDialog(
      context,
      ayahsThisSession: _sessionAyahCount,
      timeThisSession: _elapsed,
      hasanatThisSession: _sessionHasanat,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.read<AppState>();
    final surah = appState.quran.surahByNumber(widget.initialSurahNumber);
    final content = _currentOrLastContent;
    final juzProgress = appState.quran.juzProgressFor(content.surahNumber, content.ayahNumber);

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text(
          '${surah.englishName} · ${_ayahNumberForDisplay(min(_currentIndex, _pageCount - 1))}/${_ayahs.length}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: appState.isFavorite(content.surahNumber, content.ayahNumber)
                ? 'Remove from saved verses'
                : 'Add to saved verses',
            icon: Icon(
              appState.isFavorite(content.surahNumber, content.ayahNumber) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: appState.isFavorite(content.surahNumber, content.ayahNumber) ? Theme.of(context).colorScheme.primary : null,
            ),
            onPressed: _toggleFavorite,
          ),
          if (!_isTracking)
            IconButton(
              tooltip: 'Save this spot',
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: _showSaveBookmarkSheet,
            ),
          // Lives in the toolbar rather than overlaid on the ayah itself -
          // that placement collided with the left/right edge tap zones (see
          // the PageView's edge GestureDetectors below) and looked wrong
          // sitting on top of the Arabic text for short verses.
          ValueListenableBuilder<VerseAudioState>(
            valueListenable: _playback.verseState,
            builder: (context, state, _) {
              final isCurrent = state.isFor(content.surahNumber, content.ayahNumber);
              final isPlaying = isCurrent && state.status == VerseAudioStatus.playing;
              final isLoading = isCurrent && state.status == VerseAudioStatus.loading;
              return IconButton(
                tooltip: isPlaying ? 'Stop recitation' : 'Play recitation',
                icon: isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_outline_rounded),
                onPressed: () => _toggleVerseAudio(content),
              );
            },
          ),
          IconButton(
            tooltip: 'Reading options',
            icon: const Icon(Icons.tune_rounded),
            onPressed: _showReadingOptionsSheet,
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              _JuzProgressHeader(
                progress: juzProgress,
                sessionAyahCount: _sessionAyahCount,
                hasanatLabel: _formatCompactHasanat(_sessionHasanat),
                onTapJuz: () => _jumpToJuzStart(juzProgress.juzNumber),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: SkyTimerCard(today: _today),
              ),
              Expanded(
                child: Stack(
                  children: [
                    PageView.builder(
                      controller: _pageController,
                      itemCount: _itemCount,
                      pageSnapping: false,
                      physics: const QuickPageScrollPhysics(),
                      onPageChanged: _onPageChanged,
                      // Each ayah's Arabic text is expensive to lay out, and
                      // the neighbouring pages are alive during a swipe -
                      // isolating them keeps a repaint on one page from
                      // re-rasterising the others.
                      itemBuilder: (context, index) {
                        if (index >= _pageCount) {
                          final next = appState.quran.surahByNumber(widget.initialSurahNumber + 1);
                          return RepaintBoundary(
                            child: _SurahEndCard(
                              completedName: surah.englishName,
                              nextName: next.englishName,
                              nextAyahCount: next.ayahCount,
                            ),
                          );
                        }
                        return RepaintBoundary(
                          child: _AyahPage(
                            ayah: _contentAt(index),
                            bismillahText: _showsBismillah(index) ? _bismillahText : null,
                          ),
                        );
                      },
                    ),
                    // Tap zones over the outer edges only, so the centered
                    // translation-toggle button in _AyahPage stays reachable.
                    // behavior: translucent lets swipes on the PageView
                    // underneath keep working - only a stationary tap (no
                    // drag) is claimed here.
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: MediaQuery.of(context).size.width * 0.22,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: _currentIndex > 0 ? _goBack : null,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: MediaQuery.of(context).size.width * 0.22,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: _goForward,
                      ),
                    ),
                  ],
                ),
              ),
              _NavigationBar(
                canGoBack: _currentIndex > 0,
                canGoForward: _currentIndex < _pageCount - 1 || widget.initialSurahNumber < 114,
                onBack: _goBack,
                onForward: _goForward,
                onDone: _finishReading,
                ayahHasanat: appState.quran.hasanatForAyah(content.surahNumber, content.ayahNumber),
              ),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confettiController,
                blastDirection: pi / 2,
                blastDirectionality: BlastDirectionality.explosive,
                numberOfParticles: 24,
                maxBlastForce: 18,
                minBlastForce: 6,
                gravity: 0.25,
                emissionFrequency: 0.04,
                // A real, multi-colored celebration burst, not the UI's
                // monochrome palette - it's a one-off moment, not chrome,
                // so it doesn't need to follow the "accent is reserved"
                // rule the rest of the UI follows.
                colors: const [
                  Color(0xFFFFD700), // gold
                  Color(0xFFC0C0C0), // silver
                  Color(0xFFE63946), // red
                  Color(0xFF4169E1), // royal blue
                  Color(0xFF50C878), // emerald green
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact so a long session's running hasanat tally never crowds out the
/// other two chips - full precision shows up in the completion dialog
/// instead, once the session's over and there's room for it.
String _formatCompactHasanat(int n) {
  if (n < 1000) return '$n';
  if (n < 10000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '${(n / 1000).round()}k';
}

class _JuzProgressHeader extends StatelessWidget {
  final JuzProgress progress;
  final int sessionAyahCount;
  final String hasanatLabel;
  final VoidCallback onTapJuz;

  const _JuzProgressHeader({
    required this.progress,
    required this.sessionAyahCount,
    required this.hasanatLabel,
    required this.onTapJuz,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: onTapJuz,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Juz ${progress.juzNumber} · ${progress.versesLeftInJuz} verses left',
                        style: TextStyle(fontSize: 12.5, color: colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 15, color: colorScheme.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
              _StatChip(
                icon: Icons.auto_awesome_rounded,
                label: hasanatLabel,
                tooltip: 'Hasanat: the reward for reciting the Quran - 10 for every Arabic letter, earned this session.',
              ),
              const SizedBox(width: 10),
              _StatChip(
                icon: Icons.menu_book_rounded,
                label: '$sessionAyahCount',
                tooltip: 'Verses read this session.',
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.percentComplete.clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: colorScheme.outlineVariant,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;

  const _StatChip({required this.icon, required this.label, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      triggerMode: TooltipTriggerMode.tap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 3),
          Text(
            label,
            // Tabular figures give every digit the same advance width, so a
            // chip's width - and everything to its right in the row - stays
            // put as the number inside it changes.
            style: TextStyle(fontSize: 12.5, color: colorScheme.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

/// Quran text is rendered as ONE Text - one shaping run for the whole ayah.
///
/// An earlier version split the ayah on spaces into per-word widgets inside a
/// [Wrap] with artificial gaps, to force visible word separation out of a font
/// (PDMS Saleem) that set them too tight. Do not reintroduce that: splitting on
/// spaces detaches a trailing waqf/pause mark from the word it belongs to, so
/// e.g. 2:2 rendered the mark after `رَيْبَ` drifting onto `فِيْهِ`. The current
/// font spaces words correctly on its own.
///
/// Also note [TextStyle.letterSpacing] and [wordSpacing] are no-ops for RTL
/// script on this Flutter engine (flutter/flutter#177406), so they are not an
/// alternative lever here either.
class _ArabicText extends StatelessWidget {
  final String text;
  final TextStyle style;

  const _ArabicText({required this.text, required this.style});

  @override
  Widget build(BuildContext context) =>
      Text(text, textDirection: TextDirection.rtl, textAlign: TextAlign.center, style: style);
}

class _AyahPage extends StatelessWidget {
  final Ayah ayah;
  final String? bismillahText;

  const _AyahPage({required this.ayah, this.bismillahText});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appState = context.watch<AppState>();
    final useSimple = appState.useSimpleTranslation;
    final fontScale = appState.fontScale;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 48),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (bismillahText != null) ...[
                    _ArabicText(
                      text: bismillahText!,
                      style: TextStyle(
                        fontFamily: appState.quranScript.fontFamily,
                        fontSize: 27 * fontScale,
                        height: 2.1,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    alignment: Alignment.center,
                    child: _ArabicText(
                      text: ayah.arabicText,
                      style: TextStyle(fontFamily: appState.quranScript.fontFamily, fontSize: 42 * fontScale, height: 2.2),
                    ),
                  ),
                  if (appState.showTransliteration) ...[
                    const SizedBox(height: 14),
                    // Plain text, not another bordered card - it's a
                    // pronunciation aid riding along with the Arabic above
                    // it, not a third independent block competing for
                    // attention the way the translation panel does.
                    Text(
                      ayah.transliterationText,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14 * fontScale,
                        height: 1.5,
                        fontStyle: FontStyle.italic,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (appState.showTranslation) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: colorScheme.outlineVariant, width: 1),
                      ),
                      alignment: Alignment.center,
                      child: TranslationText(
                        ayah: ayah,
                        style: TextStyle(fontSize: 16 * fontScale, height: 1.6),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        const TranslationLanguageButton(),
                        if (appState.translationLanguage.isEnglish)
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: colorScheme.onSurfaceVariant,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 44),
                            ),
                            onPressed: () => appState.setUseSimpleTranslation(!useSimple),
                            child: Text(useSimple ? 'Show original translation' : "I don't understand"),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The page past the last ayah: a quiet full-screen "you finished this
/// surah" beat that swiping lands on before sliding into the next surah.
/// It exists so a swipe meets the same celebration the forward arrow gives -
/// typography-led per the app's brand, no decoration doing the talking - and
/// its entrance animation plays exactly once, on arrival.
class _SurahEndCard extends StatelessWidget {
  final String completedName;
  final String nextName;
  final int nextAyahCount;

  const _SurahEndCard({
    required this.completedName,
    required this.nextName,
    required this.nextAyahCount,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'SURAH COMPLETE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 2.4,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            completedName,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.5),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_forward_rounded, size: 15, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                'Up next · $nextName · $nextAyahCount verses',
                style: TextStyle(fontSize: 13.5, color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NavigationBar extends StatelessWidget {
  final bool canGoBack;
  final bool canGoForward;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onDone;
  final int ayahHasanat;

  const _NavigationBar({
    required this.canGoBack,
    required this.canGoForward,
    required this.onBack,
    required this.onForward,
    required this.onDone,
    required this.ayahHasanat,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton.filled(
            style: IconButton.styleFrom(
              backgroundColor: colorScheme.onSurface,
              foregroundColor: colorScheme.surface,
              disabledBackgroundColor: colorScheme.onSurface.withValues(alpha: 0.12),
              disabledForegroundColor: colorScheme.onSurface.withValues(alpha: 0.3),
            ),
            onPressed: canGoBack ? onBack : null,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.onSurface,
              foregroundColor: colorScheme.surface,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: const StadiumBorder(),
            ),
            onPressed: onDone,
            child: const Text("I'm done"),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '+$ayahHasanat',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colorScheme.primary),
              ),
              const SizedBox(height: 2),
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.onSurface,
                  foregroundColor: colorScheme.surface,
                  disabledBackgroundColor: colorScheme.onSurface.withValues(alpha: 0.12),
                  disabledForegroundColor: colorScheme.onSurface.withValues(alpha: 0.3),
                ),
                onPressed: canGoForward ? onForward : null,
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One combined sheet for everything that isn't a persistent setting:
/// jumping to a specific ayah, and the same display prefs (text size,
/// script, translation/transliteration visibility) that also live
/// permanently in Settings. These used to be two separate toolbar icons;
/// merged into one so the toolbar has room for the play-recitation button
/// without getting crowded.
class _ReadingOptionsSheet extends StatefulWidget {
  final int totalAyahs;
  final int initialAyah;
  final ValueChanged<int> onGo;
  final VoidCallback onTextSize;

  const _ReadingOptionsSheet({
    required this.totalAyahs,
    required this.initialAyah,
    required this.onGo,
    required this.onTextSize,
  });

  @override
  State<_ReadingOptionsSheet> createState() => _ReadingOptionsSheetState();
}

class _ReadingOptionsSheetState extends State<_ReadingOptionsSheet> {
  late int _selectedAyah;

  @override
  void initState() {
    super.initState();
    _selectedAyah = widget.initialAyah;
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final colorScheme = Theme.of(context).colorScheme;
    final sectionLabelStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.6,
      color: colorScheme.onSurfaceVariant,
    );

    // isScrollControlled on the showModalBottomSheet call lets this size to
    // content instead of the default half-screen cap, but jump-to-ayah plus
    // all four display settings together can still be taller than a small
    // phone's screen (more so with a larger system text size) - this second
    // layer scrolls internally as a backstop rather than overflowing.
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Reading options',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
            ),
            const SizedBox(height: 20),
            Text('JUMP TO AYAH', style: sectionLabelStyle),
            const SizedBox(height: 2),
            Text(
              'Ayah $_selectedAyah of ${widget.totalAyahs}',
              style: TextStyle(fontSize: 13.5, color: colorScheme.onSurfaceVariant),
            ),
            Slider(
              value: _selectedAyah.toDouble(),
              min: 1,
              max: widget.totalAyahs.toDouble(),
              divisions: widget.totalAyahs > 1 ? widget.totalAyahs - 1 : null,
              label: '$_selectedAyah',
              onChanged: (value) => setState(() => _selectedAyah = value.round()),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.onSurface,
                  foregroundColor: colorScheme.surface,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => widget.onGo(_selectedAyah),
                child: const Text('Go'),
              ),
            ),
            const SizedBox(height: 24),
            Divider(color: colorScheme.outlineVariant),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.format_size_rounded),
              title: const Text('Text size', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              trailing: Text(
                '${(appState.fontScale * 100).round()}%',
                style: TextStyle(fontSize: 13.5, color: colorScheme.onSurfaceVariant),
              ),
              onTap: widget.onTextSize,
            ),
            const SizedBox(height: 8),
            Text('SCRIPT', style: sectionLabelStyle),
            const SizedBox(height: 10),
            for (final script in QuranScript.values) ...[
              _CompactScriptOption(
                script: script,
                selected: appState.quranScript == script,
                onTap: () => appState.setScript(script),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Show translation',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                  ),
                ),
                Switch(value: appState.showTranslation, onChanged: appState.setShowTranslation),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Show transliteration',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                  ),
                ),
                Switch(value: appState.showTransliteration, onChanged: appState.setShowTransliteration),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TextSizeBar extends StatelessWidget {
  const _TextSizeBar();

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: colorScheme.outlineVariant))),
        padding: const EdgeInsets.fromLTRB(24, 12, 12, 12),
        child: Row(
          children: [
            const Text('A', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            // A Slider takes all the height it is offered.
            Expanded(
              child: SizedBox(
                height: 48,
                child: Slider(
                value: appState.fontScale,
                min: 0.8,
                max: 1.6,
                divisions: 16,
                semanticFormatterCallback: (value) => '${(value * 100).round()} percent',
                onChanged: appState.previewFontScale,
                onChangeEnd: appState.setFontScale,
              ),
              ),
            ),
            const Text('A', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Done', style: TextStyle(fontWeight: FontWeight.w600, color: colorScheme.onSurface)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactScriptOption extends StatelessWidget {
  final QuranScript script;
  final bool selected;
  final VoidCallback onTap;

  const _CompactScriptOption({required this.script, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? colorScheme.primary : Colors.transparent, width: 2),
          ),
          child: Row(
            children: [
              Expanded(child: Text(script.displayName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lets the reader either create a new named bookmark at the current ayah,
/// or move an existing one here — and optionally make the result the
/// bookmark shown on the home screen. Pops with the resulting bookmark's id
/// so the reading screen can pick up auto-tracking it going forward.
class _SaveBookmarkSheet extends StatefulWidget {
  final List<Bookmark> existingBookmarks;
  final int surahNumber;
  final int ayahNumber;
  final String positionLabel;

  const _SaveBookmarkSheet({
    required this.existingBookmarks,
    required this.surahNumber,
    required this.ayahNumber,
    required this.positionLabel,
  });

  @override
  State<_SaveBookmarkSheet> createState() => _SaveBookmarkSheetState();
}

class _SaveBookmarkSheetState extends State<_SaveBookmarkSheet> {
  static const _newBookmarkChoice = '__new__';

  late String _selected;
  late final TextEditingController _nameController;
  late bool _makeDefault;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selected = _newBookmarkChoice;
    _nameController = TextEditingController();
    _makeDefault = widget.existingBookmarks.isEmpty;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _selectedIsAlreadyDefault {
    if (_selected == _newBookmarkChoice) return false;
    return widget.existingBookmarks.firstWhere((b) => b.id == _selected).isDefault;
  }

  bool get _canSave => _selected != _newBookmarkChoice || _nameController.text.trim().isNotEmpty;

  Future<void> _save() async {
    setState(() => _saving = true);
    final appState = context.read<AppState>();
    String bookmarkId;
    if (_selected == _newBookmarkChoice) {
      final bookmark = await appState.createBookmark(
        name: _nameController.text.trim(),
        surahNumber: widget.surahNumber,
        ayahNumber: widget.ayahNumber,
        isDefault: _makeDefault,
      );
      bookmarkId = bookmark.id;
    } else {
      await appState.updateBookmarkPosition(_selected, widget.surahNumber, widget.ayahNumber);
      if (_makeDefault) await appState.setDefaultBookmark(_selected);
      bookmarkId = _selected;
    }
    if (mounted) Navigator.of(context).pop(bookmarkId);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Save this spot', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: colorScheme.onSurface)),
          const SizedBox(height: 4),
          Text(widget.positionLabel, style: TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          _BookmarkChoiceCard(
            selected: _selected == _newBookmarkChoice,
            onTap: () => setState(() => _selected = _newBookmarkChoice),
            icon: Icons.add_rounded,
            title: 'New bookmark',
            child: _selected == _newBookmarkChoice
                ? Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: TextField(
                      controller: _nameController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        hintText: 'e.g. Work, With the kids',
                        filled: true,
                        fillColor: colorScheme.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  )
                : null,
          ),
          if (widget.existingBookmarks.isNotEmpty) const SizedBox(height: 10),
          for (final bookmark in widget.existingBookmarks) ...[
            _BookmarkChoiceCard(
              selected: _selected == bookmark.id,
              onTap: () => setState(() => _selected = bookmark.id),
              icon: bookmark.isDefault ? Icons.home_rounded : Icons.bookmark_outline_rounded,
              title: bookmark.name,
              subtitle: 'Move here, from Surah ${bookmark.surahNumber}, ayah ${bookmark.ayahNumber}',
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _makeDefault || _selectedIsAlreadyDefault,
            onChanged: _selectedIsAlreadyDefault ? null : (value) => setState(() => _makeDefault = value),
            title: const Text('Show on home screen'),
            subtitle: Text(
              _selectedIsAlreadyDefault ? "This is already your home screen bookmark" : 'Replaces your current home screen bookmark',
              style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
            ),
            activeThumbColor: colorScheme.primary,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.onSurface,
                foregroundColor: colorScheme.surface,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: const StadiumBorder(),
              ),
              onPressed: _canSave && !_saving ? _save : null,
              child: _saving
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: colorScheme.surface),
                    )
                  : const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookmarkChoiceCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? child;

  const _BookmarkChoiceCard({
    required this.selected,
    required this.onTap,
    required this.icon,
    required this.title,
    this.subtitle,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? colorScheme.primary : Colors.transparent, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                  Icon(
                    selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant)),
              ],
              ?child,
            ],
          ),
        ),
      ),
    );
  }
}
