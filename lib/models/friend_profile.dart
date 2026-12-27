/// A friend's public profile fields (users/{uid} in Firestore) - the
/// settings and identity half of what the friends circle needs. Activity
/// numbers live separately in [FriendStats], since those are read from a
/// different document and refresh far more often.
class FriendProfile {
  final String uid;
  final String displayName;
  final String friendCode;
  final String avatarSeed;
  final bool friendsEnabled;
  final bool showStreak;
  final bool showAyahs;
  final bool showHasanat;

  const FriendProfile({
    required this.uid,
    required this.displayName,
    required this.friendCode,
    required this.avatarSeed,
    required this.friendsEnabled,
    required this.showStreak,
    required this.showAyahs,
    required this.showHasanat,
  });

  factory FriendProfile.fromMap(String uid, Map<String, dynamic> map) => FriendProfile(
        uid: uid,
        displayName: map['displayName'] as String? ?? '',
        friendCode: map['friendCode'] as String? ?? '',
        avatarSeed: map['avatarSeed'] as String? ?? '',
        friendsEnabled: map['friendsEnabled'] as bool? ?? false,
        showStreak: map['showStreak'] as bool? ?? true,
        showAyahs: map['showAyahs'] as bool? ?? true,
        showHasanat: map['showHasanat'] as bool? ?? true,
      );

  Map<String, dynamic> toMap() => {
        'displayName': displayName,
        'friendCode': friendCode,
        'avatarSeed': avatarSeed,
        'friendsEnabled': friendsEnabled,
        'showStreak': showStreak,
        'showAyahs': showAyahs,
        'showHasanat': showHasanat,
      };

  FriendProfile copyWith({bool? friendsEnabled, bool? showStreak, bool? showAyahs, bool? showHasanat}) => FriendProfile(
        uid: uid,
        displayName: displayName,
        friendCode: friendCode,
        avatarSeed: avatarSeed,
        friendsEnabled: friendsEnabled ?? this.friendsEnabled,
        showStreak: showStreak ?? this.showStreak,
        showAyahs: showAyahs ?? this.showAyahs,
        showHasanat: showHasanat ?? this.showHasanat,
      );
}

/// A friend's synced activity numbers (stats/{uid} in Firestore) - see
/// FriendProfile for the identity/settings half of a friend in the circle.
class FriendStats {
  final int currentStreak;
  final int longestStreak;
  final int ayahsToday;
  final int hasanatToday;
  final int ayahsThisWeek;
  final int hasanatThisWeek;
  final String? lastActiveDate; // yyyy-MM-dd

  /// Whether one missed day after [lastActiveDate] would be forgiven.
  final bool graceAvailable;

  const FriendStats({
    required this.currentStreak,
    required this.longestStreak,
    required this.ayahsToday,
    required this.hasanatToday,
    required this.ayahsThisWeek,
    required this.hasanatThisWeek,
    required this.lastActiveDate,
    this.graceAvailable = false,
  });

  static const zero = FriendStats(
    currentStreak: 0,
    longestStreak: 0,
    ayahsToday: 0,
    hasanatToday: 0,
    ayahsThisWeek: 0,
    hasanatThisWeek: 0,
    lastActiveDate: null,
  );

  factory FriendStats.fromMap(Map<String, dynamic> map) => FriendStats(
        currentStreak: map['currentStreak'] as int? ?? 0,
        longestStreak: map['longestStreak'] as int? ?? 0,
        ayahsToday: map['ayahsToday'] as int? ?? 0,
        hasanatToday: map['hasanatToday'] as int? ?? 0,
        ayahsThisWeek: map['ayahsThisWeek'] as int? ?? 0,
        hasanatThisWeek: map['hasanatThisWeek'] as int? ?? 0,
        lastActiveDate: map['lastActiveDate'] as String?,
        graceAvailable: map['graceAvailable'] as bool? ?? false,
      );

  Map<String, dynamic> toMap() => {
        'currentStreak': currentStreak,
        'longestStreak': longestStreak,
        'ayahsToday': ayahsToday,
        'hasanatToday': hasanatToday,
        'ayahsThisWeek': ayahsThisWeek,
        'hasanatThisWeek': hasanatThisWeek,
        'lastActiveDate': lastActiveDate,
        'graceAvailable': graceAvailable,
      };
}

/// Someone in the friends circle: identity plus stats, with any field they've
/// hidden already nulled out so the UI never has to re-check a show* flag.
class CircleMember {
  final String uid;
  final String displayName;
  final String avatarSeed;
  final int? streak;
  final int? ayahsThisWeek;
  final int? hasanatThisWeek;
  final bool isSelf;
  final bool readToday;

  const CircleMember({
    required this.uid,
    required this.displayName,
    required this.avatarSeed,
    required this.streak,
    required this.ayahsThisWeek,
    required this.hasanatThisWeek,
    this.isSelf = false,
    this.readToday = false,
  });

  static int? _daysSince(String? date, DateTime now) {
    final last = DateTime.tryParse(date ?? '');
    if (last == null) return null;
    return DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(last.year, last.month, last.day)).inDays;
  }

  /// A friend's phone only syncs when they read, so their last synced streak
  /// goes stale the moment they stop. It stands until a full day has been
  /// missed, or two when they had [grace] in hand (see streak_engine.dart).
  static bool streakStands(String? lastActiveDate, DateTime now, {bool grace = false}) {
    final days = _daysSince(lastActiveDate, now);
    return days != null && days <= (grace ? 2 : 1);
  }

  /// A friend as they've chosen to be seen: anything hidden (show*) comes
  /// through as null.
  factory CircleMember.from(FriendProfile profile, FriendStats stats, {DateTime? now}) {
    now ??= DateTime.now();
    final days = _daysSince(stats.lastActiveDate, now);
    final thisWeek = days != null && days < 7;
    return CircleMember(
      uid: profile.uid,
      displayName: profile.displayName,
      avatarSeed: profile.avatarSeed,
      streak: !profile.showStreak
          ? null
          : streakStands(stats.lastActiveDate, now, grace: stats.graceAvailable)
              ? stats.currentStreak
              : 0,
      ayahsThisWeek: !profile.showAyahs ? null : (thisWeek ? stats.ayahsThisWeek : 0),
      hasanatThisWeek: !profile.showHasanat ? null : (thisWeek ? stats.hasanatThisWeek : 0),
      readToday: days != null && days <= 0,
    );
  }
}

/// An incoming friend request, shown so the recipient can accept/decline.
class FriendRequest {
  final String fromUid;
  final String fromDisplayName;

  const FriendRequest({required this.fromUid, required this.fromDisplayName});

  factory FriendRequest.fromMap(String fromUid, Map<String, dynamic> map) =>
      FriendRequest(fromUid: fromUid, fromDisplayName: map['fromDisplayName'] as String? ?? '');
}
