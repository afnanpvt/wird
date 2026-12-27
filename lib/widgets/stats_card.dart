import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../utils/stat_formatting.dart';

/// Today, this week and all time, each drawn as the shape of that stretch:
/// the hours you read in, the days of the week, the months so far. Touch a
/// bar to see what it holds.
class StatsCard extends StatefulWidget {
  const StatsCard({super.key});

  @override
  State<StatsCard> createState() => _StatsCardState();
}

/// One bar and the numbers behind it.
class _Slice {
  final String name;
  final String axis;
  final int seconds;
  final int ayahs;
  final int hasanat;
  final Color color;

  const _Slice({
    required this.name,
    required this.axis,
    required this.color,
    this.seconds = 0,
    this.ayahs = 0,
    this.hasanat = 0,
  });
}

class _StatsCardState extends State<StatsCard> {
  static const _tabs = ['Today', 'Week', 'All time'];
  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  int _tab = 0;
  int? _selected;

  /// The colour of the sky through a day, so the bars run from night through
  /// sunrise and noon to dusk.
  static const _sky = [
    (0.0, Color(0xFF4A5C94)),
    (5.0, Color(0xFF8B7BA8)),
    (7.0, Color(0xFFD9926F)),
    (12.0, Color(0xFFDDA94B)),
    (17.0, Color(0xFFCF7440)),
    (19.5, Color(0xFFA35A78)),
    (24.0, Color(0xFF4A5C94)),
  ];

  static Color _skyAt(double hour) {
    final i = _sky.lastIndexWhere((s) => s.$1 <= hour).clamp(0, _sky.length - 2);
    final (from, a) = _sky[i];
    final (to, b) = _sky[i + 1];
    return Color.lerp(a, b, (hour - from) / (to - from))!;
  }

  static String _hourName(int h) => '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'am' : 'pm'}';

  List<_Slice> _hours(AppState s) {
    final seconds = s.readingSecondsByHour(DateTime.now());
    return [
      for (var h = 0; h < 24; h++)
        _Slice(name: 'Around ${_hourName(h)}', axis: h % 6 == 0 ? _hourName(h) : '', seconds: seconds[h], color: _skyAt(h + 0.5)),
    ];
  }

  List<_Slice> _week(AppState s, Color accent, Color accentSoft) {
    final now = DateTime.now();
    return [
      for (var i = 6; i >= 0; i--)
        () {
          final d = DateTime(now.year, now.month, now.day - i);
          final name = _days[d.weekday - 1];
          return _Slice(
            name: i == 0 ? 'Today' : name,
            axis: name.substring(0, 1),
            seconds: s.readingSecondsOn(d),
            ayahs: s.ayahsReadOn(d),
            hasanat: s.hasanatOn(d),
            color: i == 0 ? accent : accentSoft,
          );
        }(),
    ];
  }

  List<_Slice> _year(AppState s, Color accent, Color accentSoft) {
    Map<String, int> byMonth(Map<String, int> daily) {
      final out = <String, int>{};
      daily.forEach((day, v) => out.update(day.substring(0, 7), (t) => t + v, ifAbsent: () => v));
      return out;
    }

    final ayahs = byMonth(s.allDailyAyahs), hasanat = byMonth(s.allDailyHasanat), seconds = byMonth(s.allDailyReadingSeconds);
    final now = DateTime.now();
    return [
      for (var i = 11; i >= 0; i--)
        () {
          final d = DateTime(now.year, now.month - i);
          final key = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
          return _Slice(
            name: _months[d.month - 1],
            axis: _months[d.month - 1].substring(0, 1),
            seconds: seconds[key] ?? 0,
            ayahs: ayahs[key] ?? 0,
            hasanat: hasanat[key] ?? 0,
            color: i == 0 ? accent : accentSoft,
          );
        }(),
    ];
  }

  /// One true thing worth saying about this stretch.
  String _line(AppState s, List<_Slice> slices) {
    switch (_tab) {
      case 0:
        if (s.ayahsReadToday == 0) return 'One ayah is a good place to start.';
        final best = slices.reduce((a, b) => b.seconds > a.seconds ? b : a);
        return best.seconds == 0 ? 'A good start to the day.' : 'Mostly ${best.name.toLowerCase()}.';
      case 1:
        final read = slices.where((d) => d.ayahs > 0).length;
        if (read == 0) return 'A fresh week, whenever you are ready.';
        if (read == 7) return 'You read every single day.';
        return 'You read on $read ${read == 1 ? 'day' : 'days'} of the last seven.';
      default:
        final first = s.earliestLoggedDate;
        if (first == null) return 'Your story starts with one ayah.';
        final days = s.allDailyAyahs.values.where((v) => v > 0).length;
        return '$days ${days == 1 ? 'day' : 'days'} of reading since ${_months[first.month - 1]} ${first.year}.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final colorScheme = Theme.of(context).colorScheme;
    final accent = colorScheme.primary;
    final soft = Color.alphaBlend(accent.withValues(alpha: 0.42), colorScheme.surfaceContainerLow);
    final slices = switch (_tab) { 0 => _hours(s), 1 => _week(s, accent, soft), _ => _year(s, accent, soft) };
    final picked = _selected == null ? null : slices[_selected!];
    final (ayahs, seconds, hasanat) = switch ((picked, _tab)) {
      (final _Slice p?, 1 || 2) => (p.ayahs, p.seconds, p.hasanat),
      (_, 0) => (s.ayahsReadToday, s.readingSecondsToday, s.hasanatToday),
      (_, 1) => (s.ayahsReadThisWeek, s.readingSecondsThisWeek, s.hasanatThisWeek),
      _ => (s.totalAyahsRead, s.totalReadingSeconds, s.totalHasanat),
    };
    final muted = TextStyle(fontSize: 13.5, height: 1.4, color: colorScheme.onSurfaceVariant);
    final line = switch (picked) {
      null => _line(s, slices),
      final p when _tab == 0 => '${p.name}: ${p.seconds == 0 ? 'no reading' : formatDuration(p.seconds)}',
      final p => p.name,
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: BoxDecoration(color: colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Semantics(
                  button: true,
                  selected: i == _tab,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => setState(() {
                      _tab = i;
                      _selected = null;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: i == _tab ? colorScheme.surface : colorScheme.surface.withValues(alpha: 0),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        _tabs[i],
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: i == _tab ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: _Rolling(
                  value: ayahs,
                  format: (v) => v < 10000 ? '$v' : formatCompactCount(v),
                  style: const TextStyle(
                    fontSize: 46,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(ayahs == 1 ? 'ayah' : 'ayahs', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 2),
          Text(line, style: muted),
          const SizedBox(height: 20),
          _Bars(
            key: ValueKey(_tab),
            slices: slices,
            valueOf: _tab == 0 ? (b) => b.seconds : (b) => b.ayahs,
            selected: _selected,
            onSelect: (i) {
              if (i == _selected) return;
              HapticFeedback.selectionClick();
              setState(() => _selected = i);
            },
            onClear: () => setState(() => _selected = null),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              _Fact(icon: Icons.schedule_rounded, value: formatDuration(seconds), label: 'reading'),
              _Fact(icon: Icons.auto_awesome_rounded, value: formatCompactCount(hasanat), label: 'hasanat'),
              if (_tab == 2 && picked == null)
                _Fact(icon: Icons.local_fire_department_rounded, value: '${s.longestStreak}', label: 'best streak'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _Fact({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: muted),
        const SizedBox(width: 6),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 13, color: muted)),
      ],
    );
  }
}

/// A number that counts to its new value instead of jumping.
class _Rolling extends StatelessWidget {
  final int value;
  final String Function(int) format;
  final TextStyle style;

  const _Rolling({required this.value, required this.format, required this.style});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(format(v.round()), maxLines: 1, semanticsLabel: format(value), style: style),
      );
}

/// Bars that rise one after another. Slide a finger across to read them.
class _Bars extends StatelessWidget {
  static const _height = 96.0;

  final List<_Slice> slices;
  final int Function(_Slice) valueOf;
  final int? selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onClear;

  const _Bars({
    super.key,
    required this.slices,
    required this.valueOf,
    required this.selected,
    required this.onSelect,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final most = slices.map(valueOf).reduce((a, b) => a > b ? a : b);
    final n = slices.length;
    final dense = n > 12;
    return LayoutBuilder(
      builder: (context, box) {
        int at(Offset p) => (p.dx / box.maxWidth * n).floor().clamp(0, n - 1);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => at(d.localPosition) == selected ? onClear() : onSelect(at(d.localPosition)),
          onHorizontalDragUpdate: (d) => onSelect(at(d.localPosition)),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 800),
            builder: (context, t, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, slice) in slices.indexed)
                  Expanded(
                    child: Column(
                      children: [
                        SizedBox(
                          height: _height,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 150),
                              opacity: selected == null || selected == i ? 1 : 0.35,
                              child: Container(
                                margin: EdgeInsets.symmetric(horizontal: dense ? 1.5 : (n == 7 ? 7 : 4)),
                                height: () {
                                  final v = valueOf(slice);
                                  if (v == 0) return 4.0;
                                  final rise = Curves.easeOutCubic.transform(((t * 1.6) - i / n * 0.6).clamp(0.0, 1.0));
                                  return 4 + (10 + (_height - 14) * v / most) * rise;
                                }(),
                                decoration: BoxDecoration(
                                  color: valueOf(slice) == 0 ? colorScheme.outlineVariant : slice.color,
                                  borderRadius: BorderRadius.circular(dense ? 4 : 8),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Wider than its bar on the hour axis, where only
                        // every sixth bar carries a label.
                        SizedBox(
                          height: 16,
                          child: OverflowBox(
                            maxWidth: 48,
                            alignment: dense && i == 0 ? Alignment.centerLeft : Alignment.center,
                            child: Text(
                              slice.axis,
                              maxLines: 1,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: selected == i ? FontWeight.w700 : FontWeight.w500,
                                color: selected == i ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
