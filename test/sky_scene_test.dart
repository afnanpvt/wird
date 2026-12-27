import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wird/models/scenery.dart';
import 'package:wird/widgets/sky_scene.dart';

void main() {
  final day = DateTime(2026, 12, 27);

  test('travelling moves on at 2, 5, 10, 20 and 30 minutes, then every 10', () {
    int at(double m) => sceneryAt(Duration(seconds: (m * 60).round()), day: day).place.index;
    final first = at(0);
    int step(double m) => (at(m) - first) % Scenery.values.length;
    expect([1.9, 2.0, 4.9, 5.0, 10.0, 20.0, 29.9, 30.0, 39.9, 40.0].map(step), [0, 1, 1, 2, 3, 4, 4, 5, 5, 6]);
    expect(sceneryAt(const Duration(minutes: 37), day: day).progress, closeTo(0.7, 1e-9));
  });

  test('every place opens a day within ten days', () {
    final opening = {for (var i = 0; i < 10; i++) sceneryAt(Duration.zero, day: DateTime(2026, 12, 27 + i)).place};
    expect(opening.length, Scenery.values.length);
  });

  test('a chosen place stays, its light going there and back without a jump', () {
    double at(int m) => sceneryAt(Duration(minutes: m), chosen: Scenery.rain, day: day).progress;
    expect([at(0), at(5), at(10), at(15), at(20), at(95)], [0, 0.5, 1, 0.5, 0, 0.5]);
    expect(sceneryAt(const Duration(hours: 3), chosen: Scenery.rain, day: day).place, Scenery.rain);
  });

  test('the clock reads minutes, then hours', () {
    expect(clockLabel(const Duration(seconds: 7)), '0:07');
    expect(clockLabel(const Duration(minutes: 59, seconds: 59)), '59:59');
    expect(clockLabel(const Duration(hours: 1, minutes: 4, seconds: 7)), '1:04:07');
  });

  // Set SKY_SHOTS to a folder to keep the pictures.
  testWidgets('every place draws something of its own', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(412, 892) * 2;
    addTearDown(tester.view.reset);
    await tester.runAsync(SkyScene.preload);
    const elapsed = AlwaysStoppedAnimation(Duration(minutes: 5));
    final key = GlobalKey();
    final seen = <int>{};
    for (final (place, size) in [
      for (final p in Scenery.values) (p, const Size(364, 176)),
      if (Platform.environment['SKY_SHOTS'] != null)
        for (final p in Scenery.values) (p, const Size(412, 892)),
    ]) {
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(412, 892), devicePixelRatio: 2, disableAnimations: true),
        child: Center(child: RepaintBoundary(key: key, child: SizedBox.fromSize(size: size, child: SkyScene(elapsed: elapsed, place: place)))),
      ));
      await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final raw = (await image.toByteData())!.buffer.asUint32List();
        expect(raw.toSet().length, greaterThan(2000), reason: 'a flat picture in ${place.name}');
        seen.add(Object.hashAll(raw.take(4000)));
        final out = Platform.environment['SKY_SHOTS'];
        if (out != null) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/${place.name}_${size.width.round()}.png').writeAsBytesSync(png!.buffer.asUint8List());
        }
      });
    }
    expect(seen.length, greaterThanOrEqualTo(Scenery.values.length));
  });
}
