import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr/qr.dart';
import 'package:share_plus/share_plus.dart';

import '../models/friend_profile.dart';
import '../models/scenery.dart';
import '../services/app_state.dart';
import 'profile_avatar.dart';
import 'sky_scene.dart';

/// The page a friend lands on: it opens wird with the invite, or offers the
/// download first.
String inviteLink(String friendCode) => 'https://wird-site.vercel.app/add/$friendCode';

/// The friend code in anything someone might paste or scan: the code itself,
/// its last five characters, or a whole invite link. Null if there is none.
String? friendCodeIn(String text) {
  final t = text.trim().toUpperCase();
  final whole = RegExp(r'WIRD-[A-Z0-9]{5}(?![A-Z0-9])').firstMatch(t);
  if (whole != null) return whole[0];
  return RegExp(r'^[A-Z0-9]{5}$').hasMatch(t) ? 'WIRD-$t' : null;
}

/// Bringing someone into the circle: a link to send, or a QR to hold up for
/// their camera. Pops with a friend code if they were given one instead.
class InviteSheet extends StatelessWidget {
  final CircleMember me;
  final String friendCode;

  const InviteSheet({super.key, required this.me, required this.friendCode});

  Future<void> _enter(BuildContext context) async {
    final code = await showDialog<String>(context: context, builder: (_) => const _EnterInvite());
    if (code != null && context.mounted) Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _InviteCard(me: me, link: inviteLink(friendCode)),
            const SizedBox(height: 14),
            Text(
              'Together now? They can scan it with their camera.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.4, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.onSurface,
                foregroundColor: colorScheme.surface,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: const StadiumBorder(),
              ),
              onPressed: () => SharePlus.instance.share(
                ShareParams(text: 'Read Quran with me on wird: ${inviteLink(friendCode)}'),
              ),
              icon: const Icon(Icons.ios_share_rounded, size: 20),
              label: const Text('Send my link'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => _enter(context),
              child: Text('I was sent an invite', style: TextStyle(color: colorScheme.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card set in the reader's own scenery, for white text on top.
class SceneryCard extends StatelessWidget {
  static const textShadow = [Shadow(color: Color(0x80000000), blurRadius: 14)];

  /// Held mid-way through the place, where the light is at its best.
  static const _moment = AlwaysStoppedAnimation(Duration(minutes: 5));

  final Widget child;

  const SceneryCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: SkyScene(elapsed: _moment, place: context.select((AppState s) => s.scenery) ?? Scenery.lake),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.45, 1],
                    colors: [Color(0x73100E1A), Color(0x40100E1A), Color(0x59100E1A)],
                  ),
                ),
              ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(20, 24, 20, 26), child: child),
          ],
        ),
      );
}

/// Your invitation: you, a place to read in, and the code to scan.
class _InviteCard extends StatefulWidget {
  final CircleMember me;
  final String link;

  const _InviteCard({required this.me, required this.link});

  @override
  State<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends State<_InviteCard> with SingleTickerProviderStateMixin {
  late final _appear = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final _qr = QrImage(QrCode(payload: QrPayload.fromString(widget.link), errorCorrectLevel: QrErrorCorrectLevel.quartile));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _appear.value = 1;
    } else if (_appear.isDismissed) {
      _appear.forward();
    }
  }

  @override
  void dispose() {
    _appear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SceneryCard(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: ProfileAvatar(seed: widget.me.avatarSeed, size: 60),
          ),
          const SizedBox(height: 12),
          Text(
            widget.me.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.3, shadows: SceneryCard.textShadow),
          ),
          const SizedBox(height: 3),
          const Text(
            'Read Quran with me',
            style: TextStyle(color: Colors.white, fontSize: 15, height: 1.3, fontWeight: FontWeight.w500, shadows: SceneryCard.textShadow),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFDF9),
              borderRadius: BorderRadius.circular(28),
              boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 32, offset: Offset(0, 12))],
            ),
            child: Semantics(
              label: 'QR code with your invite link',
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(size: const Size.square(204), painter: _QrPainter(_qr, _appear)),
                  Image.asset('assets/images/logo_foreground.png', width: 40, height: 40, excludeFromSemantics: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EnterInvite extends StatefulWidget {
  const _EnterInvite();

  @override
  State<_EnterInvite> createState() => _EnterInviteState();
}

class _EnterInviteState extends State<_EnterInvite> {
  final _controller = TextEditingController();
  bool _wrong = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final code = friendCodeIn(_controller.text);
    if (code == null) {
      setState(() => _wrong = true);
    } else {
      Navigator.of(context).pop(code);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Paste their invite'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          hintText: 'Link or code',
          errorText: _wrong ? "That doesn't look like a wird invite" : null,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(onPressed: _submit, child: const Text('Continue')),
      ],
    );
  }
}

/// The code as round dots with soft corner markers, spreading out from the
/// middle as it appears. The middle is left clear for the logo; the code
/// carries enough spare information to be read without it.
class _QrPainter extends CustomPainter {
  final QrImage qr;
  final Animation<double> appear;

  _QrPainter(this.qr, this.appear) : super(repaint: appear);

  static const _ink = Color(0xFF2B2622);
  static const _clay = Color(0xFFA8562E);
  static const _clear = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final n = qr.moduleCount, cell = size.width / n, middle = (n - 1) / 2;
    final ink = Paint()..color = _ink;
    bool marker(int r, int c) => (r < 7 && (c < 7 || c >= n - 7)) || (r >= n - 7 && c < 7);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (!qr.isDark(r, c) || marker(r, c)) continue;
        if ((r - middle).abs() < _clear && (c - middle).abs() < _clear) continue;
        final far = sqrt(pow(r - middle, 2) + pow(c - middle, 2)) / (middle * sqrt2);
        final grown = Curves.easeOutCubic.transform(((appear.value - far * 0.6) / 0.4).clamp(0.0, 1.0));
        if (grown > 0) canvas.drawCircle(Offset((c + 0.5) * cell, (r + 0.5) * cell), cell * 0.5 * grown, ink);
      }
    }
    final solid = Curves.easeOut.transform(((appear.value - 0.5) / 0.5).clamp(0.0, 1.0));
    // Rounder outer corners than this stop some cameras finding the code.
    for (final (r, c) in [(0, 0), (0, n - 7), (n - 7, 0)]) {
      final box = Rect.fromLTWH(c * cell, r * cell, cell * 7, cell * 7);
      canvas.drawRRect(
        RRect.fromRectAndRadius(box.deflate(cell / 2), Radius.circular(cell / 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell
          ..color = _ink.withValues(alpha: solid),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box.deflate(cell * 2), Radius.circular(cell)),
        Paint()..color = _clay.withValues(alpha: solid),
      );
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.qr != qr;
}
