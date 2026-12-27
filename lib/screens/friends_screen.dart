import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/friend_profile.dart';
import '../services/app_state.dart';
import '../services/friend_nudge_checker.dart';
import '../services/friends_service.dart';
import '../widgets/friends_circle.dart';
import '../widgets/invite_sheet.dart';
import '../widgets/profile_avatar.dart';

/// Entry point for the whole Friends feature (see docs/superpowers/specs/
/// 2026-09-09-friends-social-design.md). There is no separate on/off
/// setting - this tab is always present, and tapping "Enable Friends"
/// below is itself the opt-in. Never tapping it means never provisioning a
/// Firebase Auth account or Firestore profile. Avatar and name are no
/// longer chosen here - they're core app identity set during onboarding
/// (or later from the Profile screen), and enabling Friends just publishes
/// whichever avatar is already set.
class FriendsScreen extends StatefulWidget {
  /// A friend code from an invite link that opened the app, waiting to be
  /// answered. Cleared once it has been.
  final ValueNotifier<String?> invite;

  const FriendsScreen({super.key, required this.invite});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _service = FriendsService();
  late Future<FriendProfile?> _profileFuture;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfile();
  }

  Future<FriendProfile?> _loadProfile() async {
    final hasProfile = await _service.hasProfile();
    if (!hasProfile) return null;
    return _service.getOwnProfile();
  }

  void _onSetupComplete(FriendProfile profile) {
    setState(() {
      _profileFuture = Future.value(profile);
    });
    // Someone here through an invite has that to answer first.
    if (widget.invite.value != null) return;
    // Right after they've opted in is the one moment this explanation has
    // real context - asking cold, at first app launch, would mean the OS
    // permission dialog shows with no idea why it's even being asked.
    _offerNotifications();
  }

  Future<void> _offerNotifications() async {
    final wantsNotifications = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => const _NotificationsExplainerSheet(),
    );
    if (wantsNotifications == true) {
      await FriendNudgeChecker.requestPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    // No outer Scaffold/AppBar here - both _FriendsSetup and _FriendsHome
    // below already have their own (the latter's carries the settings
    // gear icon), so this used to stack two "Friends" headers on top of
    // each other.
    return FutureBuilder<FriendProfile?>(
      future: _profileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final profile = snapshot.data;
        if (profile == null) {
          return ValueListenableBuilder<String?>(
            valueListenable: widget.invite,
            builder: (_, code, _) => _FriendsSetup(service: _service, invited: code != null, onComplete: _onSetupComplete),
          );
        }
        return _FriendsHome(service: _service, profile: profile, invite: widget.invite);
      },
    );
  }
}

/// One tap to opt in: publishes the avatar and name already set on the
/// Profile screen under a freshly generated friend code. If no name is
/// set yet, asks for one first - Friends fundamentally needs a name to
/// show to other people, unlike the rest of the app where it's optional.
/// See the class doc above.
class _FriendsSetup extends StatefulWidget {
  final FriendsService service;
  final bool invited;
  final ValueChanged<FriendProfile> onComplete;

  const _FriendsSetup({required this.service, required this.invited, required this.onComplete});

  @override
  State<_FriendsSetup> createState() => _FriendsSetupState();
}

class _FriendsSetupState extends State<_FriendsSetup> {
  bool _creating = false;
  String? _error;
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: context.read<AppState>().userName ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _confirm(String avatarSeed) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = "Add a name so your friends know it's you.");
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final appState = context.read<AppState>();
      if (appState.userName != name) await appState.saveName(name);
      final profile = await widget.service.createProfile(avatarSeed: avatarSeed, displayName: name);
      if (!mounted) return;
      widget.onComplete(profile);
    } catch (e, stack) {
      debugPrint('Friends setup failed: $e\n$stack');
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = "That didn't work. Check your connection and try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final avatarSeed = context.watch<AppState>().avatarSeed;
    return Scaffold(
      appBar: AppBar(elevation: 0, title: const Text('Friends')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (avatarSeed != null) Center(child: ProfileAvatar(seed: avatarSeed, size: 72)),
            const SizedBox(height: 20),
            Text(
              widget.invited ? 'A friend invited you' : 'Read together',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
            ),
            const SizedBox(height: 8),
            Text(
              'A small circle of people you know. They see whether you read today and the numbers you choose to show, never which verses.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, height: 1.4, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 28),
            Text('Your name', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              autocorrect: false,
              enableSuggestions: false,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                hintText: 'What should we call you?',
                filled: true,
                fillColor: colorScheme.surfaceContainerLow,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 12),
            ],
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.onSurface,
                foregroundColor: colorScheme.surface,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: const StadiumBorder(),
              ),
              onPressed: (avatarSeed == null || _creating) ? null : () => _confirm(avatarSeed),
              child: _creating
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: colorScheme.surface),
                    )
                  : Text(widget.invited ? 'Continue' : 'Start my circle'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A real confirmation moment for sending a friend request - a snackbar
/// disappears too fast and doesn't feel like anything happened; this gives
/// the action the same visual weight as the rest of the Friends flow.
class _RequestSentSheet extends StatelessWidget {
  const _RequestSentSheet();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(shape: BoxShape.circle, color: colorScheme.primary.withValues(alpha: 0.15)),
              child: Icon(Icons.mark_email_read_rounded, color: colorScheme.primary, size: 28),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Request sent',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
          ),
          const SizedBox(height: 8),
          Text(
            "Once they accept, you'll be in each other's circle.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, height: 1.4, color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.onSurface,
              foregroundColor: colorScheme.surface,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: const StadiumBorder(),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

/// Shown once, right after Friends is enabled - explains why we're about
/// to ask for notification permission before the OS dialog (which carries
/// no context of its own) actually appears.
class _NotificationsExplainerSheet extends StatelessWidget {
  const _NotificationsExplainerSheet();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.notifications_none_rounded, size: 32, color: colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            "Want a nudge when it matters?",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: colorScheme.onSurface),
          ),
          const SizedBox(height: 8),
          Text(
            "We'll only reach out for the things that matter here - a friend request, or a gentle reminder when a friend's already read today. Nothing else, and you can turn it off anytime.",
            style: TextStyle(fontSize: 13.5, height: 1.4, color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.onSurface,
              foregroundColor: colorScheme.surface,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: const StadiumBorder(),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sounds good'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Not now', style: TextStyle(color: colorScheme.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

/// The Friends home once a profile exists: the circle, anyone waiting to join
/// it, and one way to invite more.
class _FriendsHome extends StatefulWidget {
  final FriendsService service;
  final FriendProfile profile;
  final ValueNotifier<String?> invite;

  const _FriendsHome({required this.service, required this.profile, required this.invite});

  @override
  State<_FriendsHome> createState() => _FriendsHomeState();
}

class _FriendsHomeState extends State<_FriendsHome> {
  late FriendProfile _profile = widget.profile;
  late final _friendUids = widget.service.friendUids();
  late final _requests = widget.service.incomingRequests();

  Future<List<CircleMember>>? _friends;
  String _friendsKey = '';

  @override
  void initState() {
    super.initState();
    widget.invite.addListener(_answerInvite);
    WidgetsBinding.instance.addPostFrameCallback((_) => _answerInvite());
  }

  @override
  void dispose() {
    widget.invite.removeListener(_answerInvite);
    super.dispose();
  }

  /// Opened through someone's link: ask before anything is sent.
  Future<void> _answerInvite() async {
    final code = widget.invite.value;
    if (code == null || !mounted) return;
    widget.invite.value = null;
    try {
      final from = await widget.service.findByCode(code);
      if (!mounted) return;
      final yes = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (_) => _JoinSheet(from: from),
      );
      if (yes == true) await _request(code);
    } catch (e) {
      _sayWhy(e);
    }
  }

  Future<void> _invite(CircleMember me) async {
    final code = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => InviteSheet(me: me, friendCode: _profile.friendCode),
    );
    if (code != null) widget.invite.value = code;
  }

  Future<void> _request(String code) async {
    try {
      await widget.service.sendFriendRequestByCode(code);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => const _RequestSentSheet(),
      );
    } catch (e) {
      _sayWhy(e);
    }
  }

  void _sayWhy(Object e) {
    debugPrint('Invite failed: $e');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(e is ArgumentError ? '${e.message}' : "That didn't work. Check your connection and try again.")),
    );
  }

  Future<void> _remove(CircleMember member) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${member.displayName}?'),
        content: const Text("You'll leave each other's circle."),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await widget.service.removeFriend(member.uid);
    } catch (e) {
      _sayWhy(e);
    }
  }

  Future<void> _setOnline(bool online) async {
    setState(() => _profile = _profile.copyWith(friendsEnabled: online));
    await widget.service.setOnline(online);
  }

  Future<void> _setVisibility({bool? showStreak, bool? showAyahs, bool? showHasanat}) async {
    setState(() => _profile = _profile.copyWith(showStreak: showStreak, showAyahs: showAyahs, showHasanat: showHasanat));
    await widget.service.setFieldVisibility(showStreak: showStreak, showAyahs: showAyahs, showHasanat: showHasanat);
  }

  Future<void> _openSettings() async {
    final updated = await showModalBottomSheet<FriendProfile>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _FriendsSettingsSheet(
        profile: _profile,
        onOnlineChanged: _setOnline,
        onFieldChanged: _setVisibility,
      ),
    );
    if (updated != null && mounted) setState(() => _profile = updated);
  }

  Future<List<CircleMember>> _load(List<String> uids) async {
    final members = await Future.wait(uids.map((uid) async {
      try {
        final profile = await widget.service.getProfile(uid);
        if (profile == null || !profile.friendsEnabled) return null;
        return CircleMember.from(profile, await widget.service.getStats(uid));
      } catch (e) {
        debugPrint('Friend $uid not loaded: $e');
        return null; // One unreachable friend shouldn't empty the circle.
      }
    }));
    return members.nonNulls.toList();
  }

  Future<void> _refresh() async {
    final uids = _friendsKey.isEmpty ? const <String>[] : _friendsKey.split(',');
    final loaded = _load(uids);
    await loaded;
    if (mounted) setState(() => _friends = loaded);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appState = context.watch<AppState>();
    // You, from this phone's own numbers rather than what was last synced.
    final me = CircleMember(
      uid: _profile.uid,
      displayName: appState.userName ?? _profile.displayName,
      avatarSeed: appState.avatarSeed ?? _profile.avatarSeed,
      streak: appState.streakState.currentStreak,
      ayahsThisWeek: appState.ayahsReadThisWeek,
      hasanatThisWeek: appState.hasanatThisWeek,
      isSelf: true,
      readToday: appState.ayahsReadToday > 0,
    );
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: const Text('Friends'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'What friends can see',
            onPressed: _openSettings,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            _RequestsList(service: widget.service, requests: _requests),
            StreamBuilder<List<String>>(
              stream: _friendUids,
              builder: (context, snapshot) {
                final uids = snapshot.data ?? const <String>[];
                final key = uids.join(',');
                if (_friends == null || key != _friendsKey) {
                  _friendsKey = key;
                  _friends = _load(uids);
                }
                return FutureBuilder<List<CircleMember>>(
                  future: _friends,
                  builder: (context, snapshot) {
                    final friends = snapshot.data;
                    if (friends == null) {
                      return const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator()));
                    }
                    if (friends.isEmpty) return FirstInvite(me: me, onInvite: () => _invite(me));
                    return FriendsCircle(me: me, friends: friends, onRemove: _remove);
                  },
                );
              },
            ),
            const SizedBox(height: 32),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.onSurface,
                foregroundColor: colorScheme.surface,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: const StadiumBorder(),
              ),
              onPressed: () => _invite(me),
              child: const Text('Invite a friend'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when an invite link opened the app: who it is from, and one tap to
/// say yes.
class _JoinSheet extends StatelessWidget {
  final FriendProfile from;

  const _JoinSheet({required this.from});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: ProfileAvatar(seed: from.avatarSeed, size: 80)),
            const SizedBox(height: 16),
            Text(
              'Read with ${from.displayName}?',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              "You'll see when each other has read today.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.4, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.onSurface,
                foregroundColor: colorScheme.surface,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: const StadiumBorder(),
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Yes, ask them'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text('Not now', style: TextStyle(color: colorScheme.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
  }
}

/// What friends can see of you, behind the icon in the corner so the main
/// screen stays about people.
class _FriendsSettingsSheet extends StatefulWidget {
  final FriendProfile profile;
  final ValueChanged<bool> onOnlineChanged;
  final void Function({bool? showStreak, bool? showAyahs, bool? showHasanat}) onFieldChanged;

  const _FriendsSettingsSheet({required this.profile, required this.onOnlineChanged, required this.onFieldChanged});

  @override
  State<_FriendsSettingsSheet> createState() => _FriendsSettingsSheetState();
}

class _FriendsSettingsSheetState extends State<_FriendsSettingsSheet> {
  late FriendProfile _profile;

  @override
  void initState() {
    super.initState();
    _profile = widget.profile;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.of(context).pop(_profile);
      },
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('What friends can see', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: colorScheme.onSurface)),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(color: colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Visible to friends'),
                      subtitle: const Text('Off hides you completely'),
                      value: _profile.friendsEnabled,
                      onChanged: (v) {
                        setState(() => _profile = _profile.copyWith(friendsEnabled: v));
                        widget.onOnlineChanged(v);
                      },
                    ),
                    if (_profile.friendsEnabled) ...[
                      const Divider(height: 1),
                      SwitchListTile(
                        title: const Text('My streak'),
                        value: _profile.showStreak,
                        onChanged: (v) {
                          setState(() => _profile = _profile.copyWith(showStreak: v));
                          widget.onFieldChanged(showStreak: v);
                        },
                      ),
                      SwitchListTile(
                        title: const Text('My ayahs this week'),
                        value: _profile.showAyahs,
                        onChanged: (v) {
                          setState(() => _profile = _profile.copyWith(showAyahs: v));
                          widget.onFieldChanged(showAyahs: v);
                        },
                      ),
                      SwitchListTile(
                        title: const Text('My hasanat this week'),
                        value: _profile.showHasanat,
                        onChanged: (v) {
                          setState(() => _profile = _profile.copyWith(showHasanat: v));
                          widget.onFieldChanged(showHasanat: v);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestsList extends StatelessWidget {
  final FriendsService service;
  final Stream<List<FriendRequest>> requests;
  const _RequestsList({required this.service, required this.requests});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FriendRequest>>(
      stream: requests,
      builder: (context, snapshot) {
        final requests = snapshot.data ?? const [];
        // Nothing pending - this section simply doesn't exist, rather than
        // taking up space to announce its own emptiness.
        if (requests.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                requests.length == 1 ? 'Someone wants to join you' : '${requests.length} people want to join you',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              for (final request in requests) _RequestRow(service: service, request: request),
            ],
          ),
        );
      },
    );
  }
}

class _RequestRow extends StatelessWidget {
  final FriendsService service;
  final FriendRequest request;

  const _RequestRow({required this.service, required this.request});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          FutureBuilder<FriendProfile?>(
            future: service.getProfile(request.fromUid),
            builder: (context, snapshot) => snapshot.data == null
                ? CircleAvatar(radius: 18, backgroundColor: colorScheme.outlineVariant)
                : ProfileAvatar(seed: snapshot.data!.avatarSeed, size: 36),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(request.fromDisplayName, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('wants to read with you', style: TextStyle(fontSize: 13.5, color: colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Decline',
            icon: const Icon(Icons.close_rounded),
            color: colorScheme.onSurfaceVariant,
            onPressed: () async {
              try {
                await service.declineFriendRequest(request.fromUid);
              } catch (e, stack) {
                debugPrint('Decline friend request failed: $e\n$stack');
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("That didn't work. Try again.")),
                );
              }
            },
          ),
          IconButton(
            tooltip: 'Accept',
            icon: const Icon(Icons.check_circle_rounded),
            color: colorScheme.primary,
            onPressed: () async {
              try {
                await service.acceptFriendRequest(request.fromUid);
              } catch (e, stack) {
                debugPrint('Accept friend request failed: $e\n$stack');
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("That didn't work. Try again.")),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Before anyone has joined: your own place in the circle, and who it is for.
class FirstInvite extends StatelessWidget {
  final CircleMember me;
  final VoidCallback onInvite;

  const FirstInvite({super.key, required this.me, required this.onInvite});

  @override
  Widget build(BuildContext context) {
    return SceneryCard(
      child: Column(
        children: [
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: ProfileAvatar(seed: me.avatarSeed, size: 78),
              ),
              const SizedBox(width: 14),
              // The place kept for them.
              Semantics(
                button: true,
                label: 'Invite a friend',
                child: Material(
                  color: const Color(0x33FFFFFF),
                  shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onInvite,
                    child: const SizedBox.square(dimension: 84, child: Icon(Icons.add_rounded, color: Colors.white, size: 34)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          const Text(
            'Who will you read with?',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontSize: 22, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -0.3, shadows: SceneryCard.textShadow),
          ),
          const SizedBox(height: 8),
          const Text(
            "You'll see when each other has read today.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontSize: 15, height: 1.4, fontWeight: FontWeight.w500, shadows: SceneryCard.textShadow),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }
}
