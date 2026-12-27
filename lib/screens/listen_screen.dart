import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/playback_service.dart';
import '../widgets/surah_list_view.dart';
import 'now_playing_screen.dart';

/// A dedicated home for "just play something" - tapping any row starts that
/// Surah's recitation directly (via [SurahListView]'s `tapToListen: true`),
/// rather than opening the Reading screen the way the same list's rows do on
/// Browse's Surah tab. Uses [SurahListView] so the two never show different
/// data for the same surah.
class ListenScreen extends StatefulWidget {
  const ListenScreen({super.key});

  @override
  State<ListenScreen> createState() => _ListenScreenState();
}

class _ListenScreenState extends State<ListenScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(elevation: 0, title: const Text('Listen')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search by name or number',
                prefixIcon: Icon(Icons.search_rounded, color: colorScheme.onSurfaceVariant),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: Icon(Icons.close_rounded, color: colorScheme.onSurfaceVariant),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                filled: true,
                fillColor: colorScheme.surfaceContainerLow,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          if (_query.isEmpty) const _ContinueListening(),
          Expanded(child: SurahListView(query: _query, tapToListen: true)),
        ],
      ),
    );
  }
}

/// Picks the recitation up where it was left, straight into the player.
class _ContinueListening extends StatelessWidget {
  const _ContinueListening();

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<PlaybackService>();
    final appState = context.watch<AppState>();
    final point = appState.listeningPoint;
    if (point == null || playback.surahState.isActive) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    final (surahNumber, ayahIndex) = point;
    final surah = appState.quran.surahByNumber(surahNumber);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
      child: Material(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            appState.playSurah(playback, surahNumber, startAyahIndex: ayahIndex);
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NowPlayingScreen()));
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Continue listening', style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text(surah.englishName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        'Ayah ${ayahIndex + 1} of ${surah.ayahCount}',
                        style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: colorScheme.onSurface, shape: BoxShape.circle),
                  child: Icon(Icons.play_arrow_rounded, size: 30, color: colorScheme.surface),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
