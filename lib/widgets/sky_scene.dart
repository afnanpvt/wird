import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../models/scenery.dart';
import '../services/app_state.dart';

/// Which place [elapsed] has got to, and how far the light has moved there.
///
/// With a [chosen] place it stays there, the light drifting ten minutes one
/// way and ten minutes back so it never jumps. Otherwise it travels: the
/// first stretches grow (2, 5, 10, 20, 30 minutes in total), then every ten
/// minutes, starting from a different place each day.
({Scenery place, double progress}) sceneryAt(Duration elapsed, {Scenery? chosen, required DateTime day}) {
  final minutes = elapsed.inMilliseconds / 60000;
  if (chosen != null) {
    final turn = minutes / 10 % 2;
    return (place: chosen, progress: turn < 1 ? turn : 2 - turn);
  }
  const ends = [0, 2, 5, 10, 20, 30];
  final int index, start, end;
  if (minutes < ends.last) {
    index = ends.lastIndexWhere((m) => minutes >= m);
    start = ends[index];
    end = ends[index + 1];
  } else {
    final more = (minutes - ends.last) ~/ 10;
    index = ends.length - 1 + more;
    start = ends.last + more * 10;
    end = start + 10;
  }
  // Seven shares no factor with the number of places, so every place gets
  // its turn to open the day.
  final first = DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay * 7;
  return (place: Scenery.values[(first + index) % Scenery.values.length], progress: (minutes - start) / (end - start));
}

/// Time as a running clock: 4:07, or 1:04:07 past the hour.
String clockLabel(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final minutes = d.inMinutes % 60, seconds = two(d.inSeconds % 60);
  return d.inHours > 0 ? '${d.inHours}:${two(minutes)}:$seconds' : '$minutes:$seconds';
}

/// The drawn places, compiled once and shared by every scene on screen.
class _SkyArt {
  final List<ui.FragmentShader> shaders;

  _SkyArt(this.shaders);

  static final Stopwatch clock = Stopwatch()..start();
  static Future<_SkyArt>? _loading;
  static _SkyArt? loaded;

  static Future<_SkyArt> load() => _loading ??= () async {
        final noise = await _noise();
        final programs = await Future.wait([for (final p in Scenery.values) ui.FragmentProgram.fromAsset('shaders/sky_${p.name}.frag')]);
        return loaded = _SkyArt([for (final p in programs) p.fragmentShader()..setImageSampler(0, noise)]);
      }();

  /// Random values the shaders build clouds, water and rock from. Each texel
  /// also carries its right and lower neighbour, which saves lookups.
  static Future<ui.Image> _noise() {
    const n = 256;
    final rng = Random(7);
    final value = Uint8List.fromList([for (var i = 0; i < n * n; i++) rng.nextInt(256)]);
    final pixels = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final i = (y * n + x) * 4;
        pixels[i] = value[y * n + x];
        pixels[i + 1] = value[y * n + (x + 1) % n];
        pixels[i + 2] = value[(y + 1) % n * n + x];
        pixels[i + 3] = 255;
      }
    }
    final buffer = ui.ImmutableBuffer.fromUint8List(pixels);
    return buffer.then((b) async {
      final codec = await ui.ImageDescriptor.raw(b, width: n, height: n, pixelFormat: ui.PixelFormat.rgba8888).instantiateCodec();
      return (await codec.getNextFrame()).image;
    });
  }

  /// Paints a place into a small image. Drawing it at its own modest
  /// resolution keeps the cost the same on every phone, however dense the
  /// screen is.
  ui.Image render(Size size, List<(Scenery place, double progress, double fade)> layers) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (place, progress, fade) in layers) {
      final shader = shaders[place.index]
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, progress)
        ..setFloat(3, fade)
        ..setFloat(4, clock.elapsedMilliseconds / 1000);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(size.width.round(), size.height.round());
    picture.dispose();
    return image;
  }
}

/// A living landscape: the reader's chosen place, or one that changes with
/// [elapsed] (see [sceneryAt]). The light travels a little every minute.
///
/// Purely scenery: put any text on top of it from outside.
class SkyScene extends StatefulWidget {
  final ValueListenable<Duration> elapsed;

  /// The place to stay at; null travels.
  final Scenery? place;

  /// Frames per second. The scene drifts slowly, so it never needs the
  /// screen's full rate.
  final int fps;

  const SkyScene({super.key, required this.elapsed, this.place, this.fps = 24});

  static Future<void> preload() => _SkyArt.load();

  @override
  State<SkyScene> createState() => _SkySceneState();
}

class _SkySceneState extends State<SkyScene> with SingleTickerProviderStateMixin {
  static const _dissolveSeconds = 2.6;

  final _repaint = ValueNotifier(0);
  final _sinceTick = Stopwatch();
  late final Ticker _ticker;
  Duration _lastFrame = Duration.zero;

  // What is on screen, and what it is dissolving from.
  ({Scenery place, double progress})? _now;
  ({Scenery place, double progress})? _before;
  final _sinceChange = Stopwatch();

  /// The layers to draw now, starting a dissolve whenever the place changes.
  List<(Scenery, double, double)> _layers() {
    final next = sceneryAt(_smooth, chosen: widget.place, day: DateTime.now());
    if (_now != null && _now!.place != next.place) {
      _before = _now;
      _sinceChange
        ..reset()
        ..start();
    }
    _now = next;
    final fade = _before == null || !_ticker.isActive ? 1.0 : _sinceChange.elapsedMilliseconds / 1000 / _dissolveSeconds;
    if (fade >= 1) _before = null;
    return [
      if (_before case final b?) (b.place, b.progress, 1),
      (next.place, next.progress, min(fade, 1)),
    ];
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((now) {
      if (now - _lastFrame < Duration(milliseconds: 1000 ~/ widget.fps - 4)) return;
      _lastFrame = now;
      _repaint.value++;
    });
    widget.elapsed.addListener(_onTick);
    if (_SkyArt.loaded == null) {
      _SkyArt.load().then((_) {
        if (mounted) setState(() {});
      }, onError: (Object e) => debugPrint('Scenery unavailable: $e'));
    }
  }

  void _onTick() {
    _sinceTick
      ..reset()
      ..start();
    if (!_ticker.isActive) _repaint.value++;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With reduced motion the picture only changes once a second, when the
    // clock does, and places swap without the dissolve.
    final still = MediaQuery.disableAnimationsOf(context);
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) {
      _lastFrame = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(SkyScene old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place) _repaint.value++;
    if (old.elapsed == widget.elapsed) return;
    old.elapsed.removeListener(_onTick);
    widget.elapsed.addListener(_onTick);
  }

  @override
  void dispose() {
    widget.elapsed.removeListener(_onTick);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  /// Elapsed only moves once a second; this fills in between so the light
  /// glides.
  Duration get _smooth {
    final extra = min(_sinceTick.elapsedMilliseconds, 1000);
    return widget.elapsed.value + Duration(milliseconds: _ticker.isActive ? extra : 0);
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _SkyPainter(this, min(MediaQuery.devicePixelRatioOf(context), 1.5), _repaint),
        isComplex: true,
        willChange: true,
        child: const SizedBox.expand(),
      );
}

class _SkyPainter extends CustomPainter {
  final _SkySceneState scene;
  final double scale;

  _SkyPainter(this.scene, this.scale, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final art = _SkyArt.loaded;
    if (art == null) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF5B7DB1), Color(0xFFE9C7B0)],
          ).createShader(rect),
      );
      return;
    }
    // Very tall scenes (the player) are capped so they cost no more than a
    // few cards' worth of pixels.
    final s = min(scale, sqrt(420000 / (size.width * size.height)));
    final image = art.render(Size((size.width * s).ceilToDouble(), (size.height * s).ceilToDouble()), scene._layers());
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    image.dispose();
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.scale != scale || old.scene != scene;
}

/// The reading timer: scenery with the time read today, which carries on
/// from one visit to the next. Tapping it picks the scenery.
class SkyTimerCard extends StatelessWidget {
  /// Everything read today, not just since this screen opened.
  final ValueListenable<Duration> today;

  const SkyTimerCard({super.key, required this.today});

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height * 0.21).clamp(96.0, 176.0);
    const shadow = [Shadow(color: Color(0x73000000), blurRadius: 12)];
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: SkyScene(elapsed: today, place: context.select((AppState s) => s.scenery))),
            // Keeps the white time readable on the palest places.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(0, 0.1),
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00100E1A), Color(0x66100E1A)],
                ),
              ),
            ),
            Positioned(
              left: 18,
              bottom: 12,
              child: ValueListenableBuilder<Duration>(
                valueListenable: today,
                builder: (context, value, _) => Semantics(
                  label: 'Read for ${value.inMinutes} minutes today',
                  excludeSemantics: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        clockLabel(value),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.5,
                          fontFeatures: [FontFeature.tabularFigures()],
                          shadows: shadow,
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Text(
                        'today',
                        style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, shadows: shadow),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: () => showSceneryPicker(context)),
              ),
            ),
            Positioned(
              right: 4,
              bottom: 2,
              child: IconButton(
                tooltip: 'Choose scenery',
                icon: const Icon(Icons.landscape_outlined, color: Colors.white, size: 22, shadows: shadow),
                onPressed: () => showSceneryPicker(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showSceneryPicker(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _SceneryPicker(),
    );

/// Every place as a small picture. A tap applies it straight away.
class _SceneryPicker extends StatefulWidget {
  const _SceneryPicker();

  @override
  State<_SceneryPicker> createState() => _SceneryPickerState();
}

class _SceneryPickerState extends State<_SceneryPicker> {
  /// Drawn once each: a page of moving scenes would be heavy and restless.
  List<ui.Image>? _stills;

  @override
  void initState() {
    super.initState();
    _SkyArt.load().then((art) {
      if (!mounted) return;
      setState(() => _stills = [for (final p in Scenery.values) art.render(const Size(360, 220), [(p, 0.55, 1)])]);
    }, onError: (Object e) => debugPrint('Scenery unavailable: $e'));
  }

  @override
  void dispose() {
    for (final image in _stills ?? const <ui.Image>[]) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final colorScheme = Theme.of(context).colorScheme;
    final stills = _stills;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.72),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
        children: [
          const Text('Scenery', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          _SceneryTile(
            label: 'A new place as you read',
            aspectRatio: 3.6,
            images: stills == null ? null : [for (final p in [Scenery.hills, Scenery.sea, Scenery.lake, Scenery.aurora]) stills[p.index]],
            selected: appState.scenery == null,
            onTap: () => appState.setScenery(null),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 360 / 220,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final p in Scenery.values)
                _SceneryTile(
                  label: p.displayName,
                  images: stills == null ? null : [stills[p.index]],
                  selected: appState.scenery == p,
                  onTap: () => appState.setScenery(p),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Also behind the words when you listen.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 2.4, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SceneryTile extends StatelessWidget {
  final String label;
  final List<ui.Image>? images;
  final bool selected;
  final VoidCallback onTap;
  final double? aspectRatio;

  const _SceneryTile({required this.label, required this.images, required this.selected, required this.onTap, this.aspectRatio});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tile = Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        // The ring sits outside the picture with a gap, so it reads on any scene.
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: selected ? colorScheme.onSurface : Colors.transparent, width: 2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: colorScheme.surfaceContainerLow),
              if (images != null)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final i in images!) Expanded(child: RawImage(image: i, fit: BoxFit.cover))],
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x99000000)],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 8,
                bottom: 9,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
              if (selected)
                const Positioned(
                  right: 8,
                  top: 8,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.check_rounded, size: 15, color: Color(0xFF2B2622)),
                  ),
                ),
              Positioned.fill(child: Material(type: MaterialType.transparency, child: InkWell(onTap: onTap))),
            ],
          ),
        ),
      ),
    );
    return aspectRatio == null ? tile : AspectRatio(aspectRatio: aspectRatio!, child: tile);
  }
}
