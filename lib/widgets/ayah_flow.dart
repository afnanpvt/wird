import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/ayah.dart';
import '../models/quran_script.dart';
import 'translation_text.dart';

/// The words of a surah moving with its recitation: the ayah being recited is
/// bright and rests a quarter of the way down, the rest are dim. Tapping one
/// plays from there; scrolling by hand pauses the following for a moment.
///
/// Drawn in white, for use over scenery.
class AyahFlow extends StatefulWidget {
  final List<Ayah> ayahs;
  final int current;
  final QuranScript script;
  final ValueChanged<int> onTapAyah;

  /// How far through the current ayah the recitation is, from 0 to 1. An ayah
  /// taller than the screen scrolls along with it.
  final Stream<double> progress;

  const AyahFlow({
    super.key,
    required this.ayahs,
    required this.current,
    required this.script,
    required this.onTapAyah,
    required this.progress,
  });

  @override
  State<AyahFlow> createState() => _AyahFlowState();
}

class _AyahFlowState extends State<AyahFlow> {
  static const _rest = 0.25;
  static const _handsOff = Duration(seconds: 4);

  final _centre = GlobalKey();
  final _scroll = ScrollController();
  late final _keys = List.generate(widget.ayahs.length, (_) => GlobalKey());
  late StreamSubscription<double> _progress = widget.progress.listen(_drift);

  /// The list is built outwards from this ayah, so jumping anywhere in a long
  /// surah never has to lay out everything in between.
  late int _anchor = widget.current;
  DateTime _touched = DateTime(0);
  DateTime _drifted = DateTime(0);

  @override
  void didUpdateWidget(AyahFlow old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      _progress.cancel();
      _progress = widget.progress.listen(_drift);
    }
    if (old.current != widget.current) WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void dispose() {
    _progress.cancel();
    _scroll.dispose();
    super.dispose();
  }

  bool get _following => DateTime.now().difference(_touched) > _handsOff;

  RenderBox? get _currentBox => _keys[widget.current].currentContext?.findRenderObject() as RenderBox?;

  double _restingOffset(RenderBox box) =>
      RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset - _scroll.position.viewportDimension * _rest;

  void _moveTo(double offset, Duration duration, Curve curve) {
    final position = _scroll.position;
    final to = offset.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: duration, curve: curve);
    }
  }

  void _follow() {
    if (!mounted || !_following || !_scroll.hasClients) return;
    final box = _currentBox;
    if (box == null) {
      setState(() => _anchor = widget.current);
      _scroll.jumpTo(0);
    } else {
      _moveTo(_restingOffset(box), const Duration(milliseconds: 700), Curves.easeInOutCubic);
    }
  }

  void _drift(double progress) {
    final now = DateTime.now();
    if (!mounted || !_following || !_scroll.hasClients || now.difference(_drifted).inMilliseconds < 400) return;
    final box = _currentBox;
    final view = _scroll.position.viewportDimension;
    if (box == null || box.size.height < view * 0.7) return;
    _drifted = now;
    final to = _restingOffset(box) + progress * (box.size.height - view * 0.45);
    if (to > _scroll.offset + 2) _moveTo(to, const Duration(milliseconds: 450), Curves.linear);
  }

  Widget _ayah(BuildContext context, int i) {
    final current = i == widget.current;
    final ayah = widget.ayahs[i];
    return Semantics(
      key: _keys[i],
      button: true,
      selected: current,
      hint: 'Play from this ayah',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _touched = DateTime(0);
          widget.onTapAyah(i);
        },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 500),
          opacity: current ? 1 : 0.42,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 14, 28, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  ayah.arabicText,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: widget.script.fontFamily, fontSize: 31, height: 2.0, color: Colors.white),
                ),
                const SizedBox(height: 10),
                TranslationText(
                  ayah: ayah,
                  style: const TextStyle(fontSize: 15.5, height: 1.5, fontWeight: FontWeight.w500, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, 0.12, 0.86, 1],
        colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
      ).createShader(rect),
      child: NotificationListener<UserScrollNotification>(
        onNotification: (n) {
          if (n.direction != ScrollDirection.idle) _touched = DateTime.now();
          return false;
        },
        child: LayoutBuilder(
          builder: (context, box) => CustomScrollView(
            controller: _scroll,
            center: _centre,
            anchor: _rest,
            slivers: [
              SliverList.builder(itemCount: _anchor, itemBuilder: (context, i) => _ayah(context, _anchor - 1 - i)),
              SliverList.builder(
                key: _centre,
                itemCount: widget.ayahs.length - _anchor,
                itemBuilder: (context, i) => _ayah(context, _anchor + i),
              ),
              // Room for the last ayah to come to rest in the same place.
              SliverToBoxAdapter(child: SizedBox(height: box.maxHeight * 0.6)),
            ],
          ),
        ),
      ),
    );
  }
}
