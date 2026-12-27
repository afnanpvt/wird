import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/feature_flags.dart';
import '../services/app_state.dart';
import '../services/friend_nudge_checker.dart';
import '../services/friends_service.dart';
import '../services/host_channel.dart';
import '../services/playback_service.dart';
import '../widgets/coach_tour.dart';
import '../widgets/invite_sheet.dart';
import '../widgets/mini_player_bar.dart';
import 'bookmarks_screen.dart';
import 'browse_screen.dart';
import 'friends_screen.dart';
import 'home_screen.dart';
import 'listen_screen.dart';
import 'reading_screen.dart';

/// Persistent bottom-tab shell around the app's five top-level destinations.
///
/// Replaces the earlier design where Browse, Bookmarks, and Settings were
/// only reachable by scrolling down Home and tapping a button, or a small
/// icon inside a card - on a short screen the Browse button in particular
/// could sit below the fold, so a first-run reader had to be told to scroll
/// before they could even see it. A bottom bar puts all five destinations on
/// screen, always, on every screen.
///
/// Each tab is a genuine [IndexedStack] entry, not something pushed onto the
/// Navigator - so switching tabs never rebuilds another tab's scroll
/// position or in-progress state, and none of them show a back arrow (there
/// is nothing to pop back to; they're siblings, not a stack).
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  late final PlaybackService _playback;

  /// A friend code from an invite link, for the Friends tab to answer.
  final _invite = ValueNotifier<String?>(null);

  final _continueReadingKey = GlobalKey();
  final _browseTabKey = GlobalKey();
  final _profileButtonKey = GlobalKey();
  final _friendsService = FeatureFlags.friendsEnabled ? FriendsService() : null;

  @override
  void initState() {
    super.initState();
    _playback = context.read<PlaybackService>();
    if (FeatureFlags.friendsEnabled) {
      WidgetsBinding.instance.addObserver(this);
      _checkFriendNudges();
    }
    // Lets a finished Surah advance into the next one on its own, without
    // PlaybackService needing to know about QuranRepository or the reciter
    // setting itself - see AppState.playSurah.
    _playback.configureAutoAdvance((nextSurahNumber) => context.read<AppState>().playSurah(_playback, nextSurahNumber));
    _playback.addListener(_rememberListening);
    HostChannel.listen(_openLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final appState = context.read<AppState>();
      if (appState.hasSeenCoachTour) return;
      appState.markCoachTourSeen();
      CoachTour.show(context, [
        CoachStep(
          targetKey: _continueReadingKey,
          title: 'Pick up where you left off',
          description: "This always points to your last read ayah, so you never lose your place.",
        ),
        CoachStep(
          targetKey: _browseTabKey,
          title: 'Browse any Surah or Juz',
          description: "Jump anywhere in the Quran whenever you want, without disturbing your progress.",
        ),
        CoachStep(
          targetKey: _profileButtonKey,
          title: 'Your profile',
          description: "Change your name, script, theme, translation style, or Friends settings here.",
        ),
      ]);
    });
  }

  /// wird://add/WIRD-7F3K2 from a friend's invite, wird://read/94/5 from the
  /// verse widget. Links come from outside, so anything malformed is ignored.
  void _openLink(Uri link) {
    if (!mounted) return;
    final parts = link.pathSegments;
    final navigator = Navigator.of(context);
    if (link.host == 'add' && parts.length == 1 && FeatureFlags.friendsEnabled) {
      final code = friendCodeIn(parts[0]);
      if (code == null) return;
      navigator.popUntil((route) => route.isFirst);
      setState(() => _selectedIndex = 4);
      _invite.value = code;
    } else if (link.host == 'read' && parts.length == 2) {
      final surah = int.tryParse(parts[0]) ?? 0;
      final ayah = int.tryParse(parts[1]) ?? 0;
      final ayahs = context.read<AppState>().quran.ayahsForSurah(surah).length;
      if (ayah < 1 || ayah > ayahs) return;
      navigator.popUntil((route) => route.isFirst);
      navigator.push(MaterialPageRoute(
        builder: (_) => ReadingScreen(initialSurahNumber: surah, initialAyahNumber: ayah, updatesContinuePoint: false),
      ));
    }
  }

  void _rememberListening() {
    final state = _playback.surahState;
    if (state.isActive) context.read<AppState>().saveListeningPoint(state.surahNumber!, state.currentAyahIndex);
  }

  @override
  void dispose() {
    _playback.removeListener(_rememberListening);
    _invite.dispose();
    if (FeatureFlags.friendsEnabled) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// See FriendNudgeChecker's class doc: this is the foreground half of
  /// "notice a friend read today", run once on app start (here) and again
  /// on every resume ([didChangeAppLifecycleState]) - the background half
  /// is registerPeriodicNudgeCheck's workmanager task for when the app
  /// isn't open at all.
  void _checkFriendNudges() {
    final service = _friendsService;
    if (service == null) return;
    FriendNudgeChecker.checkAndNotify(service);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkFriendNudges();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(continueReadingKey: _continueReadingKey, profileButtonKey: _profileButtonKey),
          const BrowseScreen(),
          const ListenScreen(),
          const BookmarksScreen(),
          if (FeatureFlags.friendsEnabled) FriendsScreen(invite: _invite),
        ],
      ),
      // Explicit theming rather than the Material 3 defaults, to keep this
      // bar on the same monochrome-with-accent-for-active-state rule as the
      // rest of the app (see DESIGN.md) instead of picking up whatever
      // derived secondaryContainer tone falls out of the custom ColorScheme.
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayerBar(),
          NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: colorScheme.surfaceContainerLow,
              indicatorColor: colorScheme.primary.withValues(alpha: 0.14),
              iconTheme: WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                  color: states.contains(WidgetState.selected) ? colorScheme.primary : colorScheme.onSurfaceVariant,
                ),
              ),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => TextStyle(
                  fontSize: 12,
                  fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
                  color: states.contains(WidgetState.selected) ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            child: Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: colorScheme.outlineVariant, width: 1))),
              child: NavigationBar(
                elevation: 0,
                selectedIndex: _selectedIndex,
                onDestinationSelected: (index) => setState(() => _selectedIndex = index),
                destinations: [
                  const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
                  NavigationDestination(
                    icon: KeyedSubtree(key: _browseTabKey, child: const Icon(Icons.explore_outlined)),
                    selectedIcon: const Icon(Icons.explore_rounded),
                    label: 'Browse',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.headphones_outlined),
                    selectedIcon: Icon(Icons.headphones_rounded),
                    label: 'Listen',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.bookmark_outline_rounded),
                    selectedIcon: Icon(Icons.bookmark_rounded),
                    label: 'Bookmarks',
                  ),
                  if (FeatureFlags.friendsEnabled)
                    const NavigationDestination(
                      icon: Icon(Icons.people_outline_rounded),
                      selectedIcon: Icon(Icons.people_rounded),
                      label: 'Friends',
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
