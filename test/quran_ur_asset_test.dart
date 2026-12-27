import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Urdu translation lines up with the Arabic, ayah for ayah', () {
    List<dynamic> load(String name) =>
        (jsonDecode(File('assets/data/$name.json').readAsStringSync()) as Map<String, dynamic>)['quran'] as List;
    final arabic = load('quran_ar_uthmani');
    final urdu = load('quran_ur_jalandhari');
    expect(urdu.length, 6236);
    for (var i = 0; i < arabic.length; i++) {
      expect([urdu[i]['chapter'], urdu[i]['verse']], [arabic[i]['chapter'], arabic[i]['verse']]);
      expect(urdu[i]['text'], isNotEmpty);
    }
  });
}
