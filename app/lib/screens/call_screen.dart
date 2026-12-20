import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../calls/call_manager.dart';
import '../data/db.dart';
import '../data/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_widgets.dart';
import '../l10n.dart';

/// Sits above the whole app and shows the call screen whenever a call is
/// ringing or running, wherever the user is.
class CallOverlay extends StatelessWidget {
  final Widget child;
  const CallOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final calls = Services.of(context).calls;
    return ValueListenableBuilder<CallInfo?>(
      valueListenable: calls.call,
      builder: (context, c, _) => Stack(children: [
        child,
        if (c != null)
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 220),
              builder: (context, t, w) => Opacity(opacity: t, child: w),
              child: CallScreen(info: c),
            ),
          ),
      ]),
    );
  }
}

class CallScreen extends StatefulWidget {
  final CallInfo info;
  const CallScreen({super.key, required this.info});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.info.phase == CallPhase.active) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _status(CallInfo c) => switch (c.phase) {
        CallPhase.ringingOut => tr('Ring ho rahi hai…', 'Ringing…'),
        CallPhase.ringingIn => c.video ? tr('Video call aa rahi hai', 'Incoming video call') : tr('Voice call aa rahi hai', 'Incoming voice call'),
        CallPhase.connecting => tr('Jor rahe hain…', 'Connecting…'),
        CallPhase.active => formatDuration(DateTime.now().difference(c.connectedAt ?? DateTime.now())),
        CallPhase.ended => c.note ?? tr('Call khatam', 'Call ended'),
      };

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final cm = s.calls;
    final c = widget.info;
    final showVideo = c.video && c.phase == CallPhase.active;
    return Material(
      color: Brand.charcoal,
      child: StreamBuilder<Contact?>(
        stream: s.db.watchContact(c.peerId),
        builder: (context, snap) {
          final name = (snap.data?.name.isNotEmpty ?? false) ? snap.data!.name : (snap.data?.phone ?? '');
          return Stack(children: [
            if (showVideo)
              Positioned.fill(child: RTCVideoView(cm.remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)),
            if (c.video && !c.cameraOff && c.phase != CallPhase.ringingIn && c.phase != CallPhase.ended)
              Positioned(
                right: 16,
                top: 48,
                width: 110,
                height: 150,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ColoredBox(
                    color: Colors.black,
                    child: RTCVideoView(cm.localRenderer, mirror: true, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                  ),
                ),
              ),
            SafeArea(
              child: Column(children: [
                const SizedBox(height: 24),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.lock_rounded, size: 13, color: Colors.white54),
                  const SizedBox(width: 4),
                  Text('End-to-end encrypted', style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 12)),
                ]),
                if (!showVideo) ...[
                  const SizedBox(height: 48),
                  _Pulse(active: c.phase == CallPhase.ringingIn || c.phase == CallPhase.ringingOut, child: Avatar(name: name, seed: c.peerId, size: 120, photo: snap.data?.photo ?? '')),
                ],
                const SizedBox(height: 20),
                Text(name, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(_status(c), style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 15)),
                if (c.note != null && c.phase != CallPhase.ended)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(c.note!, style: const TextStyle(color: Color(0xFFFFB4BA), fontSize: 13)),
                  ),
                const Spacer(),
                if (c.phase == CallPhase.ringingIn)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 48),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      _RoundButton(icon: Icons.call_end_rounded, color: Brand.crimson, label: 'Reject', onTap: cm.decline),
                      _RoundButton(
                        icon: c.video ? Icons.videocam_rounded : Icons.call_rounded,
                        color: Brand.mint,
                        label: tr('Uthayein', 'Answer'),
                        onTap: cm.accept,
                      ),
                    ]),
                  )
                else if (c.phase != CallPhase.ended)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 40),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      _RoundButton(
                        icon: c.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                        color: c.muted ? Colors.white : Colors.white24,
                        iconColor: c.muted ? Brand.charcoal : Colors.white,
                        label: c.muted ? 'Unmute' : 'Mute',
                        onTap: cm.toggleMute,
                      ),
                      if (c.video)
                        _RoundButton(
                          icon: c.cameraOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                          color: c.cameraOff ? Colors.white : Colors.white24,
                          iconColor: c.cameraOff ? Brand.charcoal : Colors.white,
                          label: 'Camera',
                          onTap: cm.toggleCamera,
                        ),
                      if (c.video)
                        _RoundButton(icon: Icons.cameraswitch_rounded, color: Colors.white24, label: 'Switch', onTap: cm.switchCamera),
                      _RoundButton(icon: Icons.call_end_rounded, color: Brand.crimson, label: tr('Khatam', 'End'), onTap: cm.hangUp),
                    ]),
                  )
                else
                  const SizedBox(height: 120),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;
  const _RoundButton({required this.icon, required this.color, required this.label, required this.onTap, this.iconColor = Colors.white});

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: color,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 64, height: 64, child: Icon(icon, color: iconColor, size: 30)),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
      ]);
}

/// Gentle breathing ring around the avatar while ringing.
class _Pulse extends StatefulWidget {
  final bool active;
  final Widget child;
  const _Pulse({required this.active, required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Container(
        padding: EdgeInsets.all(8 + 10 * _c.value),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Brand.crimson.withValues(alpha: 0.25 * (1 - _c.value)),
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}
