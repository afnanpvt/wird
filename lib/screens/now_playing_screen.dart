import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/playback_service.dart';
import '../widgets/ayah_flow.dart';
import '../widgets/sky_scene.dart';

const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

String _speedLabel(double s) => s == s.roundToDouble() ? s.toStringAsFixed(1) : '$s';

/// Full-screen listening - the counterpart to [MiniPlayerBar], expanded. The
/// words follow the recitation over the same scenery the reading timer uses,
/// travelling on as the listening goes on.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  late final PlaybackService _playback = context.read<PlaybackService>();
  late final _listened = ValueNotifier(_playback.listened);
  late final _clock = Timer.periodic(const Duration(seconds: 1), (_) => _listened.value = _playback.listened);

  late final Stream<double> _progress = _playback.player.positionStream.map((_) => _playback.ayahProgress).asBroadcastStream();

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    _listened.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final playback = context.watch<PlaybackService>();
    final state = playback.surahState;

    if (!state.isActive) {
      // The Surah finished or was stopped while this screen was open (e.g.
      // reaching the end of Surah 114) - nothing left to show.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
      return const Scaffold(body: SizedBox.shrink());
    }

    final ayahs = appState.quran.ayahsForSurah(state.surahNumber!);

    return Scaffold(
      backgroundColor: const Color(0xFF14121C),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Close player',
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          children: [
            Text(state.surahName ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            if (state.reciterName != null)
              Text(state.reciterName!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: Colors.white70)),
          ],
        ),
        actions: [_MoreButton(playback: playback)],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: SkyScene(elapsed: _listened, place: appState.scenery)),
          // Keeps white words readable over the brightest places.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.5, 1],
                colors: [Color(0x99100E1A), Color(0x8C100E1A), Color(0xCC100E1A)],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: AyahFlow(
                    key: ValueKey(state.surahNumber),
                    ayahs: ayahs,
                    current: state.currentAyahIndex.clamp(0, ayahs.length - 1),
                    script: appState.quranScript,
                    progress: _progress,
                    onTapAyah: playback.seekToAyahIndex,
                  ),
                ),
                _Controls(playback: playback, progress: _progress),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  final PlaybackService playback;
  final Stream<double> progress;

  const _Controls({required this.playback, required this.progress});

  @override
  Widget build(BuildContext context) {
    final state = playback.surahState;
    final isLoading = state.status == SurahPlaybackStatus.loading;
    final isPlaying = state.status == SurahPlaybackStatus.playing;
    final failed = state.status == SurahPlaybackStatus.error;
    final i = state.currentAyahIndex;
    final repeating = playback.loopCurrentAyah;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: IconTheme(
        data: const IconThemeData(color: Colors.white),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (failed)
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('No connection. Tap an ayah to try again.', style: TextStyle(fontSize: 13.5, color: Colors.white)),
              ),
            _SurahBar(playback: playback, progress: progress),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: repeating ? 'Stop repeating' : 'Repeat this ayah',
                  isSelected: repeating,
                  style: IconButton.styleFrom(backgroundColor: repeating ? Colors.white24 : null, foregroundColor: Colors.white),
                  icon: const Icon(Icons.repeat_one_rounded),
                  onPressed: () => playback.setLoopCurrentAyah(!repeating),
                ),
                IconButton(
                  iconSize: 34,
                  tooltip: 'Previous ayah',
                  color: Colors.white,
                  disabledColor: Colors.white38,
                  icon: const Icon(Icons.skip_previous_rounded),
                  onPressed: i > 0 ? () => playback.seekToAyahIndex(i - 1) : null,
                ),
                SizedBox.square(
                  dimension: 72,
                  child: IconButton.filled(
                    tooltip: isPlaying ? 'Pause' : 'Play',
                    style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF14121C)),
                    icon: isLoading
                        ? const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF14121C)),
                          )
                        : Icon(isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 38),
                    onPressed: playback.togglePlayPause,
                  ),
                ),
                IconButton(
                  iconSize: 34,
                  tooltip: 'Next ayah',
                  color: Colors.white,
                  disabledColor: Colors.white38,
                  icon: const Icon(Icons.skip_next_rounded),
                  onPressed: i < state.ayahCount - 1 ? () => playback.seekToAyahIndex(i + 1) : null,
                ),
                _SleepButton(playback: playback),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// How far through the surah the recitation is. Dragging moves by ayah.
class _SurahBar extends StatefulWidget {
  final PlaybackService playback;
  final Stream<double> progress;

  const _SurahBar({required this.playback, required this.progress});

  @override
  State<_SurahBar> createState() => _SurahBarState();
}

class _SurahBarState extends State<_SurahBar> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final state = widget.playback.surahState;
    final count = state.ayahCount;
    return StreamBuilder<double>(
      stream: widget.progress,
      builder: (context, snapshot) {
        final value = _dragging ?? state.currentAyahIndex + (snapshot.data ?? 0);
        final number = value.floor().clamp(0, count - 1) + 1;
        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white30,
                thumbColor: Colors.white,
                overlayColor: Colors.white24,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: value.clamp(0, count.toDouble()),
                max: count.toDouble(),
                semanticFormatterCallback: (v) => 'Ayah ${v.floor().clamp(0, count - 1) + 1} of $count',
                onChanged: (v) => setState(() => _dragging = v),
                onChangeEnd: (v) {
                  widget.playback.seekToAyahIndex(v.floor().clamp(0, count - 1));
                  setState(() => _dragging = null);
                },
              ),
            ),
            Text(
              'Ayah $number of $count',
              style: const TextStyle(fontSize: 13, color: Colors.white70, fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ],
        );
      },
    );
  }
}

class _SleepButton extends StatelessWidget {
  final PlaybackService playback;

  const _SleepButton({required this.playback});

  @override
  Widget build(BuildContext context) {
    final on = playback.sleepSet;
    return PopupMenuButton<int>(
      tooltip: 'Sleep timer',
      icon: Icon(on ? Icons.bedtime_rounded : Icons.bedtime_outlined, color: Colors.white),
      style: IconButton.styleFrom(backgroundColor: on ? Colors.white24 : null),
      // -1 is the end of the surah, 0 switches the timer off.
      onSelected: (minutes) => playback.setSleep(
        after: minutes > 0 ? Duration(minutes: minutes) : null,
        atSurahEnd: minutes == -1,
      ),
      itemBuilder: (context) => [
        if (playback.sleepAt != null)
          PopupMenuItem(
            enabled: false,
            child: Text('Stops at ${TimeOfDay.fromDateTime(playback.sleepAt!).format(context)}'),
          ),
        for (final m in const [10, 20, 30, 60]) PopupMenuItem(value: m, child: Text('Stop in $m minutes')),
        const PopupMenuItem(value: -1, child: Text('Stop after this surah')),
        if (on) const PopupMenuItem(value: 0, child: Text('Timer off')),
      ],
    );
  }
}

class _MoreButton extends StatelessWidget {
  final PlaybackService playback;

  const _MoreButton({required this.playback});

  @override
  Widget build(BuildContext context) {
    final surah = playback.surahState.surahNumber!;
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More',
      icon: const Icon(Icons.more_horiz_rounded, color: Colors.white),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        for (final s in _speeds)
          CheckedPopupMenuItem(value: () => playback.setSpeed(s), checked: playback.speed == s, child: Text('${_speedLabel(s)}x speed')),
        const PopupMenuDivider(),
        PopupMenuItem(value: () => showSceneryPicker(context), child: const Text('Scenery')),
        if (surah < 114) PopupMenuItem(value: () => playback.skipToSurah(surah + 1), child: const Text('Next surah')),
        if (surah > 1) PopupMenuItem(value: () => playback.skipToSurah(surah - 1), child: const Text('Previous surah')),
        PopupMenuItem(value: playback.stopSurah, child: const Text('Stop listening')),
      ],
    );
  }
}
