import 'package:flutter_test/flutter_test.dart';
import 'package:wird/models/friend_profile.dart';

void main() {
  test("a friend's streak only stands while they are still keeping it", () {
    final now = DateTime(2026, 12, 27, 0, 30);
    expect(CircleMember.streakStands('2026-12-27', now), isTrue);
    expect(CircleMember.streakStands('2026-12-26', now), isTrue);
    expect(CircleMember.streakStands('2026-12-25', now), isFalse);
    expect(CircleMember.streakStands('2026-12-25', now, grace: true), isTrue);
    expect(CircleMember.streakStands('2026-12-24', now, grace: true), isFalse);
    expect(CircleMember.streakStands(null, now), isFalse);
  });
}
