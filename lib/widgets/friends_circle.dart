import 'dart:math';

import 'package:flutter/material.dart';

import '../models/friend_profile.dart';
import '../utils/stat_formatting.dart';
import 'profile_avatar.dart';

/// Everyone reading together, sitting in a circle with you in the middle.
/// A ring around someone means they have read today. Nobody is ranked; tap a
/// person to see how they are doing.
class FriendsCircle extends StatelessWidget {
  final CircleMember me;
  final List<CircleMember> friends;
  final ValueChanged<CircleMember> onRemove;

  const FriendsCircle({super.key, required this.me, required this.friends, required this.onRemove});

  /// More than this no longer fits around one table.
  static const _seats = 6;

  String get _line {
    final read = [for (final f in friends) if (f.readToday) f];
    if (read.isEmpty) return me.readToday ? 'You read today.' : 'A quiet day so far.';
    final names = [if (me.readToday) 'You', for (final f in read) f.displayName];
    final who = switch (names.length) {
      1 => names[0],
      2 => '${names[0]} and ${names[1]}',
      3 => '${names[0]}, ${names[1]} and ${names[2]}',
      final n => '${names[0]}, ${names[1]} and ${n - 2} others',
    };
    return '$who read today.';
  }

  void _open(BuildContext context, CircleMember member) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => _MemberSheet(
          member: member,
          onRemove: member.isSelf
              ? null
              : () {
                  Navigator.of(sheet).pop();
                  onRemove(member);
                },
        ),
      );

  @override
  Widget build(BuildContext context) {
    Widget seat(CircleMember m, double size) => _Seat(member: m, size: size, onTap: () => _open(context, m));
    return Column(
      children: [
        Text(_line, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.35, fontWeight: FontWeight.w700)),
        const SizedBox(height: 20),
        if (friends.length > _seats)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 20,
            children: [seat(me, 64), for (final f in friends) seat(f, 64)],
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final side = min(box.maxWidth, 360.0);
              final radius = side / 2 - _Seat.widthFor(64) / 2;
              return SizedBox(
                width: side,
                height: side,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: radius * 2,
                      height: radius * 2,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: 1.5),
                      ),
                    ),
                    seat(me, 84),
                    for (final (i, f) in friends.indexed)
                      Transform.translate(
                        offset: Offset.fromDirection(-pi / 2 + 2 * pi * i / friends.length, radius),
                        transformHitTests: true,
                        child: seat(f, 64),
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _Seat extends StatelessWidget {
  final CircleMember member;
  final double size;
  final VoidCallback onTap;

  const _Seat({required this.member, required this.size, required this.onTap});

  static double widthFor(double size) => size + 24;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final name = member.isSelf ? 'You' : member.displayName;
    return Semantics(
      button: true,
      label: '$name, ${member.readToday ? 'read today' : 'not read yet today'}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: widthFor(size),
          // Hides the circle's line where someone is sitting on it.
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: member.readToday ? colorScheme.primary : colorScheme.outlineVariant, width: 3),
                ),
                child: ProfileAvatar(seed: member.avatarSeed, size: size - 12),
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberSheet extends StatelessWidget {
  final CircleMember member;
  final VoidCallback? onRemove;

  const _MemberSheet({required this.member, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant);
    final facts = [
      if (member.streak != null) ('${member.streak}', 'day streak'),
      if (member.ayahsThisWeek != null) ('${member.ayahsThisWeek}', 'ayahs this week'),
      if (member.hasanatThisWeek != null) (formatCompactCount(member.hasanatThisWeek!), 'hasanat this week'),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: ProfileAvatar(seed: member.avatarSeed, size: 72)),
            const SizedBox(height: 12),
            Text(member.displayName, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(member.readToday ? 'Read today' : 'Not read yet today', textAlign: TextAlign.center, style: muted),
            const SizedBox(height: 20),
            for (final (value, label) in facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: muted)),
                    Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            if (onRemove != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: onRemove,
                child: Text('Remove from my circle', style: TextStyle(color: colorScheme.onSurfaceVariant)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
