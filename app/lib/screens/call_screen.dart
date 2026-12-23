import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/companion.dart';

import '../calls/call_audio.dart';
import '../calls/call_manager.dart';
import '../calls/voice_fx.dart';
import '../data/db.dart';
import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_widgets.dart';

/// Sits above the whole app: the call screen while a call rings or runs, or a
/// small bubble when the user minimised it to do something else.
class CallOverlay extends StatelessWidget {
  final Widget child;
  const CallOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final calls = Services.of(context).calls;
    return AnimatedBuilder(
      animation: Listenable.merge([calls.call, calls.minimized]),
      builder: (context, _) {
        final c = calls.call.value;
        final small = calls.minimized.value && c != null && c.phase != CallPhase.ringingIn;
        return Stack(children: [
          child,
          if (c != null && small) _Bubble(info: c),
          if (c != null && !small)
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 220),
                builder: (context, t, w) => Opacity(opacity: t, child: w),
                child: CallScreen(info: c),
              ),
            ),
        ]);
      },
    );
  }
}

String callStatus(CallInfo c) => switch (c.phase) {
      _ when c.reconnecting => tr('Dobara jor rahe hain…', 'Reconnecting…'),
      CallPhase.ringingOut => tr('Ring ho rahi hai…', 'Ringing…'),
      CallPhase.ringingIn => c.video ? tr('Video call aa rahi hai', 'Incoming video call') : tr('Voice call aa rahi hai', 'Incoming voice call'),
      CallPhase.connecting => tr('Jor rahe hain…', 'Connecting…'),
      CallPhase.active => formatDuration(DateTime.now().difference(c.connectedAt ?? DateTime.now())),
      CallPhase.ended => c.note ?? tr('Call khatam', 'Call ended'),
    };

/// Ticks once a second while a call is on, so the timer moves.
mixin _Ticking<T extends StatefulWidget> on State<T> {
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}

class CallScreen extends StatefulWidget {
  final CallInfo info;
  const CallScreen({super.key, required this.info});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with _Ticking {
  bool _swapped = false; // my video big, theirs small

  @override
  Widget build(BuildContext context) {
    MascotTopics.at(context, 'call');
    final s = Services.of(context);
    final cm = s.calls;
    final c = widget.info;
    final live = c.phase != CallPhase.ended && c.phase != CallPhase.ringingIn;
    final theirs = c.remoteVideo && c.phase == CallPhase.active;
    final mine = c.camOn && live;
    final big = (_swapped && mine) || (!theirs && mine) ? cm.localRenderer : (theirs ? cm.remoteRenderer : null);
    final small = big == cm.remoteRenderer && mine ? cm.localRenderer : (big == cm.localRenderer && theirs ? cm.remoteRenderer : null);
    return Material(
      color: Brand.charcoal,
      child: StreamBuilder<Contact?>(
        stream: s.db.watchContact(c.peerId),
        builder: (context, snap) {
          final name = (snap.data?.name.isNotEmpty ?? false) ? snap.data!.name : (snap.data?.phone ?? '');
          return Stack(children: [
            if (big == null)
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(center: Alignment(0.9, -1), radius: 1.4, colors: [Color(0xFF5B1D26), Brand.charcoal]),
                  ),
                ),
              )
            else
              Positioned.fill(
                child: RTCVideoView(big, mirror: big == cm.localRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
              ),
            if (big != null)
              // Keeps the white text readable over a bright picture.
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0xB3000000)],
                        stops: [0, 0.25, 0.6, 1],
                      ),
                    ),
                  ),
                ),
              ),
            if (small != null)
              Positioned(
                right: 16,
                top: MediaQuery.paddingOf(context).top + 64,
                width: 112,
                height: 156,
                child: GestureDetector(
                  onTap: () => setState(() => _swapped = !_swapped),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: ColoredBox(
                      color: Colors.black,
                      child: RTCVideoView(small, mirror: small == cm.localRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                    ),
                  ),
                ),
              ),
            SafeArea(
              child: Column(children: [
                _TopBar(info: c, onMinimize: live ? () => cm.minimized.value = true : null),
                if (c.waiting != null) _WaitingBanner(waiting: c.waiting!),
                if (big == null) ...[
                  const Spacer(flex: 2),
                  _Pulse(
                    active: c.phase == CallPhase.ringingIn || c.phase == CallPhase.ringingOut || c.reconnecting,
                    child: Avatar(name: name, seed: c.peerId, size: 128, photo: snap.data?.photo ?? ''),
                  ),
                  const SizedBox(height: 22),
                ] else
                  const Spacer(flex: 5),
                Text(name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(callStatus(c), style: TextStyle(color: c.reconnecting ? const Color(0xFFFFD166) : Colors.white.withValues(alpha: 0.78), fontSize: 15.5)),
                if (c.note != null && c.phase != CallPhase.ended)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(c.note!, style: const TextStyle(color: Color(0xFFFFB4BA), fontSize: 13)),
                  ),
                if (live && c.phase == CallPhase.active && c.remoteVideo == false && c.camOn)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(tr('Un ka camera band hai', 'Their camera is off'), style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 13)),
                  ),
                const Spacer(flex: 3),
                if (c.phase == CallPhase.ringingIn)
                  _IncomingButtons(info: c)
                else if (c.phase != CallPhase.ended)
                  _Controls(info: c)
                else
                  const SizedBox(height: 140),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final CallInfo info;
  final VoidCallback? onMinimize;
  const _TopBar({required this.info, this.onMinimize});

  @override
  Widget build(BuildContext context) {
    final q = info.quality;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 0),
      child: Row(children: [
        IconButton(
          tooltip: tr('Chhota karein', 'Minimise'),
          onPressed: onMinimize,
          icon: Icon(Icons.keyboard_arrow_down_rounded, color: onMinimize == null ? Colors.transparent : Colors.white, size: 30),
        ),
        Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.lock_rounded, size: 13, color: Colors.white60),
            const SizedBox(width: 4),
            Flexible(child: Text('End-to-end encrypted', overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12.5))),
            if (info.remoteFx) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: tr('Un ki taraf magic voice on hai', 'They are using a voice effect'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                  child: Text(tr('🎭 Voice effect', '🎭 Voice effect'), style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ),
            ],
          ]),
        ),
        SizedBox(
          width: 48,
          child: info.phase == CallPhase.active
              ? Tooltip(
                  message: switch (q) {
                    CallQuality.good => tr('Achha connection', 'Good connection'),
                    CallQuality.weak => tr('Kamzor connection', 'Weak connection'),
                    CallQuality.bad => tr('Bohat kamzor connection', 'Poor connection'),
                  },
                  child: Icon(
                    switch (q) {
                      CallQuality.good => Icons.signal_cellular_alt_rounded,
                      CallQuality.weak => Icons.signal_cellular_alt_2_bar_rounded,
                      CallQuality.bad => Icons.signal_cellular_alt_1_bar_rounded,
                    },
                    color: switch (q) {
                      CallQuality.good => Colors.white70,
                      CallQuality.weak => const Color(0xFFFFD166),
                      CallQuality.bad => const Color(0xFFFF7B85),
                    },
                  ),
                )
              : null,
        ),
      ]),
    );
  }
}

class _WaitingBanner extends StatelessWidget {
  final WaitingCall waiting;
  const _WaitingBanner({required this.waiting});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        elevation: 6,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
          child: StreamBuilder<Contact?>(
            stream: s.db.watchContact(waiting.peerId),
            builder: (context, snap) {
              final name = (snap.data?.name.isNotEmpty ?? false) ? snap.data!.name : (snap.data?.phone ?? '');
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Avatar(name: name, seed: waiting.peerId, size: 40, photo: snap.data?.photo ?? ''),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.charcoal)),
                      Text(waiting.video ? tr('Video call kar rahe hain', 'Video calling you') : tr('Call kar rahe hain', 'Calling you'),
                          style: const TextStyle(color: Colors.black54, fontSize: 13)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: Brand.crimson),
                      onPressed: s.calls.declineWaiting,
                      child: Text(tr('Reject', 'Decline')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Brand.mint),
                      onPressed: s.calls.answerWaiting,
                      child: Text(tr('Ye khatam, woh uthayein', 'End & answer'), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ]),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

class _IncomingButtons extends StatelessWidget {
  final CallInfo info;
  const _IncomingButtons({required this.info});

  @override
  Widget build(BuildContext context) {
    final cm = Services.of(context).calls;
    return Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        _RoundButton(icon: Icons.call_end_rounded, color: Brand.crimson, label: tr('Reject', 'Decline'), onTap: cm.decline, size: 70),
        _RoundButton(
          icon: info.video ? Icons.videocam_rounded : Icons.call_rounded,
          color: Brand.mint,
          label: tr('Uthayein', 'Answer'),
          onTap: cm.accept,
          size: 70,
        ),
      ]),
    );
  }
}

class _Controls extends StatelessWidget {
  final CallInfo info;
  const _Controls({required this.info});

  @override
  Widget build(BuildContext context) {
    final cm = Services.of(context).calls;
    final c = info;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          if (cm.audio.supported) _AudioButton(calls: cm),
          _RoundButton(
            icon: c.camOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
            on: c.camOn,
            label: tr('Camera', 'Camera'),
            onTap: cm.toggleCamera,
          ),
          _RoundButton(
            icon: c.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
            on: c.muted,
            label: c.muted ? tr('Unmute', 'Unmute') : tr('Mute', 'Mute'),
            onTap: cm.toggleMute,
          ),
          if (c.camOn && !c.sharing) _RoundButton(icon: Icons.cameraswitch_rounded, label: tr('Palatein', 'Flip'), onTap: cm.switchCamera),
        ]),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _RoundButton(
            icon: Icons.record_voice_over_rounded,
            on: c.voiceFx != 'none',
            label: c.voiceFx == 'none' ? tr('Magic voice', 'Magic voice') : VoiceFx.label(c.voiceFx),
            onTap: () => pickVoiceFx(context, c.voiceFx, cm.setVoiceFx),
          ),
          if (c.connectedAt != null)
            _RoundButton(
              icon: c.sharing ? Icons.stop_screen_share_rounded : Icons.screen_share_rounded,
              on: c.sharing,
              label: c.sharing ? tr('Share band', 'Stop sharing') : tr('Screen share', 'Share screen'),
              onTap: cm.toggleScreenShare,
            ),
          _RoundButton(icon: Icons.call_end_rounded, color: Brand.crimson, label: '', onTap: cm.hangUp, size: 64, wide: true),
        ]),
      ]),
    );
  }
}

/// Speaker on/off; with a headset around, a list to choose from.
class _AudioButton extends StatelessWidget {
  final CallManager calls;
  const _AudioButton({required this.calls});

  static IconData iconFor(AudioRoute? r) => switch (r) {
        AudioRoute.bluetooth => Icons.bluetooth_audio_rounded,
        AudioRoute.wired => Icons.headset_rounded,
        AudioRoute.earpiece => Icons.phone_in_talk_rounded,
        _ => Icons.volume_up_rounded,
      };

  static String nameOf(AudioRoute r) => switch (r) {
        AudioRoute.bluetooth => 'Bluetooth',
        AudioRoute.wired => tr('Headphones', 'Headphones'),
        AudioRoute.earpiece => tr('Phone (kaan se)', 'Phone'),
        AudioRoute.speaker => tr('Speaker', 'Speaker'),
      };

  Future<void> _pick(BuildContext context) async {
    final r = await showModalBottomSheet<AudioRoute>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final r in [AudioRoute.bluetooth, AudioRoute.wired, AudioRoute.earpiece, AudioRoute.speaker])
            if (calls.audio.routes.value.contains(r))
              ListTile(
                leading: Icon(iconFor(r)),
                title: Text(nameOf(r)),
                trailing: calls.audio.route.value == r ? const Icon(Icons.check_rounded, color: Brand.mint) : null,
                onTap: () => Navigator.pop(ctx, r),
              ),
        ]),
      ),
    );
    if (r != null) await calls.chooseAudio(r);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([calls.audio.route, calls.audio.routes]),
        builder: (context, _) {
          final r = calls.audio.route.value;
          final headset = calls.audio.routes.value.any((x) => x == AudioRoute.bluetooth || x == AudioRoute.wired);
          return _RoundButton(
            icon: iconFor(headset ? r : AudioRoute.speaker),
            on: headset ? r != AudioRoute.earpiece : r == AudioRoute.speaker,
            label: headset ? nameOf(r ?? AudioRoute.speaker) : tr('Speaker', 'Speaker'),
            onTap: headset ? () => _pick(context) : calls.toggleSpeaker,
          );
        },
      );
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final bool on;
  final String label;
  final VoidCallback onTap;
  final double size;
  final bool wide;
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.on = false,
    this.size = 58,
    this.wide = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = color ?? (on ? Colors.white : Colors.white.withValues(alpha: 0.16));
    final fg = color != null ? Colors.white : (on ? Brand.charcoal : Colors.white);
    return Semantics(
      button: true,
      toggled: color == null ? on : null,
      label: label.isEmpty ? tr('Call khatam karein', 'End call') : label,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: bg,
          shape: wide ? const StadiumBorder() : const CircleBorder(),
          child: InkWell(
            customBorder: wide ? const StadiumBorder() : const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: wide ? size * 2.2 : size, height: size, child: Icon(icon, color: fg, size: size * 0.46)),
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(height: 7),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ]),
    );
  }
}

/// The call while the user chats or reads: drag it anywhere, tap to go back.
class _Bubble extends StatefulWidget {
  final CallInfo info;
  const _Bubble({required this.info});

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> with _Ticking {
  Offset? _at;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final c = widget.info;
    final video = c.remoteVideo && c.phase == CallPhase.active;
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final size = video ? const Size(118, 166) : const Size(196, 60);
    final at = _at ?? Offset(screen.width - size.width - 14, screen.height - size.height - pad.bottom - 96);
    Offset clamp(Offset o) => Offset(
          o.dx.clamp(8, screen.width - size.width - 8),
          o.dy.clamp(pad.top + 8, screen.height - size.height - pad.bottom - 8),
        );
    return Positioned(
      left: clamp(at).dx,
      top: clamp(at).dy,
      width: size.width,
      height: size.height,
      child: GestureDetector(
        onPanUpdate: (d) => setState(() => _at = clamp(at + d.delta)),
        onTap: () => s.calls.minimized.value = false,
        child: Material(
          elevation: 10,
          color: Brand.charcoal,
          borderRadius: BorderRadius.circular(video ? 18 : 30),
          clipBehavior: Clip.antiAlias,
          child: video
              ? Stack(children: [
                  Positioned.fill(child: RTCVideoView(s.calls.remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)),
                  Positioned(left: 8, bottom: 6, child: Text(callStatus(c), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600))),
                ])
              : StreamBuilder<Contact?>(
                  stream: s.db.watchContact(c.peerId),
                  builder: (context, snap) {
                    final name = (snap.data?.name.isNotEmpty ?? false) ? snap.data!.name : (snap.data?.phone ?? '');
                    return Row(children: [
                      const SizedBox(width: 8),
                      Avatar(name: name, seed: c.peerId, size: 42, photo: snap.data?.photo ?? ''),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text(callStatus(c), maxLines: 1, style: const TextStyle(color: Brand.mint, fontSize: 12)),
                        ]),
                      ),
                      IconButton(
                        tooltip: tr('Call khatam karein', 'End call'),
                        onPressed: s.calls.hangUp,
                        icon: const Icon(Icons.call_end_rounded, color: Brand.crimson),
                      ),
                    ]);
                  },
                ),
        ),
      ),
    );
  }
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

/// Chooses a magic voice (in a call, or the default in Settings).
Future<void> pickVoiceFx(BuildContext context, String current, Future<void> Function(String id) apply) async {
  final id = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Magic voice', 'Magic voice'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(tr('Sirf mazay ke liye. Saamne wale ko pata chalta hai ke effect on hai.', 'Just for fun. The other person sees that an effect is on.'),
              style: TextStyle(color: Theme.of(ctx).hintColor)),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final (fx, label, emoji) in VoiceFx.all)
              ChoiceChip(
                avatar: Text(emoji),
                label: Text(label),
                selected: fx == current,
                onSelected: (_) => Navigator.pop(ctx, fx),
              ),
          ]),
          if (!VoiceFx.supported)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(tr('Is device par abhi sirf Android phones par chalti hai.', 'For now it works on Android phones only.'), style: TextStyle(color: Theme.of(ctx).hintColor)),
            ),
        ]),
      ),
    ),
  );
  if (id != null) await apply(id);
}
