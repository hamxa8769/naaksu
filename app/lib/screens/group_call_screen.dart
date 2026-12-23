import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/companion.dart';

import '../calls/group_call.dart';
import '../data/db.dart';
import '../data/db_social.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'call_screen.dart' show pickVoiceFx, OverlayHost;

/// A group call above every screen: the invitation, or the call itself.
class GroupCallOverlay extends StatelessWidget {
  final Widget child;
  const GroupCallOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final gc = Services.of(context).groupCalls;
    return ValueListenableBuilder<GroupCallState?>(
      valueListenable: gc.state,
      builder: (context, s, _) => Stack(children: [
        child,
        if (s != null)
          Positioned.fill(
            child: OverlayHost(
              child: ValueListenableBuilder<GroupCallState?>(
                valueListenable: gc.state,
                builder: (context, s, _) => s == null
                    ? const SizedBox.shrink()
                    : (s.phase == GroupCallPhase.invited ? _Invite(s: s) : _GroupCallScreen(s: s)),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Invite extends StatelessWidget {
  final GroupCallState s;
  const _Invite({required this.s});

  @override
  Widget build(BuildContext context) {
    final sv = Services.of(context);
    return Material(
      color: Brand.charcoal,
      child: SafeArea(
        child: FutureBuilder<Group?>(
          future: sv.db.group(s.groupId),
          builder: (context, g) => Column(children: [
            const Spacer(),
            Avatar(name: g.data?.name ?? 'Group', seed: s.groupId, size: 110, group: true),
            const SizedBox(height: 16),
            Text(g.data?.name ?? 'Group', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(s.video ? tr('Group video call', 'Group video call') : tr('Group voice call', 'Group voice call'), style: const TextStyle(color: Colors.white70, fontSize: 16)),
            const Spacer(flex: 2),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _Round(icon: Icons.call_end_rounded, color: Brand.crimson, label: tr('Rehne dein', 'Ignore'), onTap: sv.groupCalls.decline),
              _Round(icon: s.video ? Icons.videocam_rounded : Icons.call_rounded, color: Brand.mint, label: tr('Shamil hon', 'Join'), onTap: sv.groupCalls.join),
            ]),
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}

class _GroupCallScreen extends StatelessWidget {
  final GroupCallState s;
  const _GroupCallScreen({required this.s});

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'call');
    final sv = Services.of(context);
    final gc = sv.groupCalls;
    return Material(
      color: const Color(0xFF15161C),
      child: SafeArea(
        child: Column(children: [
          FutureBuilder<Group?>(
            future: sv.db.group(s.groupId),
            builder: (context, g) => Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Text(g.data?.name ?? 'Group', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                Text(
                  switch (s.phase) {
                    GroupCallPhase.joining => tr('Jor rahe hain…', 'Connecting…'),
                    GroupCallPhase.ended => tr('Call khatam', 'Call ended'),
                    _ => s.note ?? tr('End-to-end encrypted', 'End-to-end encrypted'),
                  },
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ]),
            ),
          ),
          Expanded(
            child: ValueListenableBuilder<Map<String, GroupPeer>>(
              valueListenable: gc.peers,
              builder: (context, peers, _) {
                final tiles = <Widget>[
                  _Tile(name: tr('Aap', 'You'), avatarName: sv.myName, seed: sv.myId, renderer: gc.localRenderer, showVideo: s.camOn, mirror: true, muted: s.muted),
                  for (final p in peers.values) _PeerTile(peer: p),
                ];
                if (peers.isEmpty) {
                  tiles.add(Center(
                    child: Text(tr('Doosron ka intezar…', 'Waiting for others…'), style: const TextStyle(color: Colors.white54)),
                  ));
                }
                // Everyone fits on screen: a grid shaped by the space there is.
                return LayoutBuilder(builder: (context, box) {
                  final n = tiles.length;
                  final wide = box.maxWidth > box.maxHeight;
                  final cols = n <= 1 ? 1 : (n == 2 ? (wide ? 2 : 1) : (wide ? (n <= 4 ? 2 : 3) : 2));
                  final rows = (n / cols).ceil();
                  final w = (box.maxWidth - 16 - 8 * (cols - 1)) / cols;
                  final h = (box.maxHeight - 16 - 8 * (rows - 1)) / rows;
                  return GridView.count(
                    crossAxisCount: cols,
                    padding: const EdgeInsets.all(8),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: (w / h).clamp(0.4, 2.5),
                    children: tiles,
                  );
                });
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _Round(icon: s.muted ? Icons.mic_off_rounded : Icons.mic_rounded, color: s.muted ? Colors.white : Colors.white24, iconColor: s.muted ? Colors.black : Colors.white, label: s.muted ? tr('Unmute', 'Unmute') : tr('Mute', 'Mute'), onTap: gc.toggleMute),
              _Round(icon: s.camOn ? Icons.videocam_rounded : Icons.videocam_off_rounded, color: s.camOn ? Colors.white24 : Colors.white, iconColor: s.camOn ? Colors.white : Colors.black, label: tr('Camera', 'Camera'), onTap: gc.toggleCamera),
              _Round(icon: Icons.volume_up_rounded, color: Colors.white24, label: tr('Speaker', 'Speaker'), onTap: gc.audio.toggleSpeaker),
              _Round(icon: Icons.record_voice_over_rounded, color: s.voiceFx == 'none' ? Colors.white24 : Brand.mint, label: tr('Magic', 'Magic'), onTap: () => pickVoiceFx(context, s.voiceFx, gc.setVoiceFx)),
              _Round(icon: Icons.call_end_rounded, color: Brand.crimson, label: tr('Chhorein', 'Leave'), onTap: gc.leave),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _PeerTile extends StatelessWidget {
  final GroupPeer peer;
  const _PeerTile({required this.peer});

  @override
  Widget build(BuildContext context) => FutureBuilder<Contact?>(
        future: Services.of(context).db.contact(peer.userId),
        builder: (context, c) => _Tile(
          name: (c.data?.name.isNotEmpty ?? false) ? c.data!.name : '…',
          seed: peer.userId,
          renderer: peer.renderer,
          showVideo: peer.video && peer.connected,
          photo: c.data?.photo ?? '',
          connecting: !peer.connected,
        ),
      );
}

class _Tile extends StatelessWidget {
  final String name, seed, photo;
  final String? avatarName; // initials when it is not the label ("You")
  final RTCVideoRenderer renderer;
  final bool showVideo, mirror, muted, connecting;
  const _Tile({required this.name, this.avatarName, required this.seed, required this.renderer, required this.showVideo, this.photo = '', this.mirror = false, this.muted = false, this.connecting = false});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          color: const Color(0xFF262833),
          child: Stack(fit: StackFit.expand, children: [
            if (showVideo)
              RTCVideoView(renderer, mirror: mirror, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
            else
              Center(child: Avatar(name: avatarName ?? name, seed: seed, size: 72, photo: photo)),
            // Audio still plays from a hidden view when the camera is off.
            if (!showVideo) Opacity(opacity: 0, child: SizedBox(width: 1, height: 1, child: RTCVideoView(renderer))),
            Positioned(
              left: 10,
              bottom: 8,
              child: Row(children: [
                if (muted) const Icon(Icons.mic_off_rounded, size: 16, color: Colors.white),
                Text(connecting ? '$name · ${tr('jor rahe hain', 'connecting')}' : name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
      );
}

class _Round extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;
  const _Round({required this.icon, required this.color, required this.label, required this.onTap, this.iconColor = Colors.white});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        // The label below the circle is part of the button too.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Material(
              color: color,
              shape: const CircleBorder(),
              child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: Padding(padding: const EdgeInsets.all(15), child: Icon(icon, color: iconColor, size: 26))),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ]),
        ),
      );
}
