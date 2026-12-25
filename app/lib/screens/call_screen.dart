import 'dart:async';

import 'package:flutter/foundation.dart';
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
import '../widgets/screen_picker.dart';

/// Sits above the whole app: the call screen while a call rings or runs, or a
/// small bubble when the user minimised it to do something else.
class CallOverlay extends StatelessWidget {
  final Widget child;
  const CallOverlay({super.key, required this.child});

  /// The call's own navigator: its sheets and menus.
  static final navigator = GlobalKey<NavigatorState>();

  /// The phone's back button during a call: closes an open menu, else makes the
  /// call small. It never ends the call or moves the page below it.
  static bool back(CallManager calls) {
    final c = calls.call.value;
    if (c == null || (calls.minimized.value && c.phase != CallPhase.ringingIn)) return false;
    final nav = navigator.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    } else if (c.phase != CallPhase.ringingIn && c.phase != CallPhase.ended) {
      calls.minimized.value = true;
    }
    return true;
  }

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
                child: OverlayHost(navigatorKey: navigator, child: AnimatedBuilder(
                  animation: calls.call,
                  builder: (context, _) => calls.call.value == null ? const SizedBox.shrink() : CallScreen(info: calls.call.value!),
                )),
              ),
            ),
        ]);
      },
    );
  }
}

String callStatus(CallInfo c) => switch (c.phase) {
      _ when c.reconnecting => tr('Dobara jor rahe hain…', 'Reconnecting…'),
      CallPhase.ringingOut => c.ringing ? tr('Ghanti baj rahi hai…', 'Ringing…') : tr('Call ja rahi hai…', 'Calling…'),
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
  bool _chrome = true; // buttons and names shown (a tap on video hides them)
  Timer? _hide;

  /// In a video call the buttons step aside after a few quiet seconds.
  void _poke({bool toggle = false}) {
    setState(() => _chrome = toggle ? !_chrome : true);
    _hide?.cancel();
    if (_chrome) _hide = Timer(const Duration(seconds: 6), () => mounted ? setState(() => _chrome = false) : null);
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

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
    final videoCall = big != null;
    final low = MediaQuery.sizeOf(context).height < 560; // half a phone's screen
    // While I share, "Stop" is always one tap away.
    final chrome = _chrome || !videoCall || c.sharing || c.phase != CallPhase.active;
    // Their screen is shown whole (not cropped); people and my own screen fill the view.
    final fitWhole = big == cm.remoteRenderer && c.remoteSharing;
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
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _poke(toggle: true),
                  child: ColoredBox(
                    color: Colors.black,
                    // Two fingers (or the wheel) zoom into a shared screen.
                    child: InteractiveViewer(
                      key: ValueKey(fitWhole),
                      panEnabled: fitWhole,
                      scaleEnabled: fitWhole,
                      maxScale: 5,
                      // The key: a browser keeps showing the first picture otherwise.
                      child: RTCVideoView(big, key: ObjectKey(big),
                          mirror: big == cm.localRenderer && c.frontCam,
                          objectFit: fitWhole ? RTCVideoViewObjectFit.RTCVideoViewObjectFitContain : RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                    ),
                  ),
                ),
              ),
            if (big != null && chrome)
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
                top: MediaQuery.paddingOf(context).top + (c.sharing || c.remoteSharing ? 112 : 64), // below the sharing note
                width: 112,
                height: 156,
                child: GestureDetector(
                  onTap: () => setState(() => _swapped = !_swapped),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: ColoredBox(
                      color: Colors.black,
                      child: Stack(fit: StackFit.expand, children: [
                              RTCVideoView(small, key: ObjectKey(small), mirror: small == cm.localRenderer && c.frontCam, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                              if (small == cm.localRenderer && c.camOn)
                                Positioned(
                                  right: 6,
                                  bottom: 6,
                                  child: Semantics(
                                    button: true,
                                    label: tr('Camera palatein', 'Flip camera'),
                                    child: GestureDetector(
                                      onTap: cm.switchCamera,
                                      child: const CircleAvatar(radius: 18, backgroundColor: Color(0x99000000), child: Icon(Icons.cameraswitch_rounded, color: Colors.white, size: 19)),
                                    ),
                                  ),
                                ),
                            ]),
                    ),
                  ),
                ),
              ),
            SafeArea(
              child: IgnorePointer(
                ignoring: !chrome,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: chrome ? 1 : 0,
                  child: Column(children: [
                _TopBar(info: c, title: videoCall ? name : null, onMinimize: live ? () => cm.minimized.value = true : null),
                if (c.sharing) _ShareBanner(onStop: cm.toggleScreenShare),
                if (c.remoteSharing && c.phase == CallPhase.active)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _Chip(icon: Icons.screen_share_rounded, text: tr('$name apni screen dikha rahe hain', '$name is sharing their screen')),
                  ),
                if (c.waiting != null) _WaitingBanner(waiting: c.waiting!),
                if (big == null) ...[
                  const Spacer(flex: 2),
                  _Pulse(
                    active: c.phase == CallPhase.ringingIn || c.phase == CallPhase.ringingOut || c.reconnecting,
                    child: Avatar(name: name, seed: c.peerId, size: low ? 72 : 128, photo: snap.data?.photo ?? ''),
                  ),
                  SizedBox(height: low ? 8 : 22),
                  Text(name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(callStatus(c), style: TextStyle(color: c.reconnecting ? const Color(0xFFFFD166) : Colors.white.withValues(alpha: 0.78), fontSize: 15.5)),
                ],
                // Over a picture everything stays at the top, never in its middle.
                if (c.note != null && c.phase != CallPhase.ended)
                  Padding(padding: const EdgeInsets.only(top: 6), child: _Chip(icon: Icons.info_outline_rounded, text: c.note!)),
                if (live && c.phase == CallPhase.active && c.remoteVideo == false && c.camOn)
                  Padding(padding: const EdgeInsets.only(top: 6), child: _Chip(icon: Icons.videocam_off_rounded, text: tr('Un ka camera band hai', 'Their camera is off'))),
                const Spacer(flex: 3),
                if (c.phase == CallPhase.ringingIn)
                  _IncomingButtons(info: c)
                else if (c.phase != CallPhase.ended)
                  _Controls(info: c, onUse: videoCall ? _poke : null)
                else
                  const SizedBox(height: 140),
              ]),
                ),
              ),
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
  final String? title; // over a picture: who, and how long
  const _TopBar({required this.info, this.onMinimize, this.title});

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
          child: title != null
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(title!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(callStatus(info),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: info.reconnecting ? const Color(0xFFFFD166) : Colors.white70, fontSize: 13)),
                ])
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.lock_rounded, size: 13, color: Colors.white60),
            const SizedBox(width: 4),
            Flexible(child: Text('End-to-end encrypted', overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12.5))),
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

/// The call's buttons, WhatsApp style: one bar of round buttons, with the
/// less used ones (screen share, flip, magic voice) behind "more".
class _Controls extends StatelessWidget {
  final CallInfo info;
  final VoidCallback? onUse; // any button keeps the buttons on screen
  const _Controls({required this.info, this.onUse});

  @override
  Widget build(BuildContext context) {
    final cm = Services.of(context).calls;
    final c = info;
    VoidCallback use(VoidCallback f) => () {
          onUse?.call();
          f();
        };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xE61F2029),
              borderRadius: BorderRadius.circular(40),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _BarButton(icon: Icons.more_horiz_rounded, label: tr('Aur', 'More'), onTap: use(() => _more(context, cm, c))),
              _BarButton(
                icon: c.camOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                on: c.camOn,
                label: c.camOn ? tr('Camera band', 'Turn camera off') : tr('Camera on', 'Turn camera on'),
                onTap: use(cm.toggleCamera),
              ),
              if (cm.audio.supported) _AudioButton(calls: cm, compact: true, onUse: onUse),
              _BarButton(
                icon: c.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                on: c.muted,
                label: c.muted ? tr('Unmute', 'Unmute') : tr('Mute', 'Mute'),
                onTap: use(cm.toggleMute),
              ),
              _BarButton(icon: Icons.call_end_rounded, color: Brand.crimson, label: tr('Call khatam', 'End call'), onTap: cm.hangUp),
            ]),
          ),
        ),
      ),
    );
  }

  static Future<void> _share(BuildContext context, CallManager cm, CallInfo c) async {
    if (c.sharing || kIsWeb || (defaultTargetPlatform != TargetPlatform.windows && defaultTargetPlatform != TargetPlatform.linux)) {
      return cm.toggleScreenShare();
    }
    final source = await pickScreen(sheetContext(context));
    if (source != null) await cm.toggleScreenShare(source: source);
  }

  static Future<void> _more(BuildContext context, CallManager cm, CallInfo c) => showModalBottomSheet<void>(
        context: sheetContext(context),
        backgroundColor: const Color(0xFF1F2029),
        showDragHandle: true,
        builder: (ctx) {
          Widget item(IconData icon, String title, String? sub, VoidCallback onTap, {bool on = false}) => ListTile(
                leading: CircleAvatar(
                  backgroundColor: on ? Colors.white : Colors.white.withValues(alpha: 0.12),
                  child: Icon(icon, color: on ? Brand.charcoal : Colors.white),
                ),
                title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                subtitle: sub == null ? null : Text(sub, style: const TextStyle(color: Colors.white60)),
                onTap: () {
                  Navigator.pop(ctx);
                  onTap();
                },
              );
          return SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (c.connectedAt != null)
                item(
                  c.sharing ? Icons.stop_screen_share_rounded : Icons.screen_share_rounded,
                  c.sharing ? tr('Screen share band karein', 'Stop sharing screen') : tr('Screen share karein', 'Share screen'),
                  c.sharing ? null : tr('Doosra aap ki screen dekhega', 'They will see your screen'),
                  () => _share(context, cm, c),
                  on: c.sharing,
                ),
              if (c.camOn && !c.sharing) item(Icons.cameraswitch_rounded, tr('Camera palatein', 'Flip camera'), null, cm.switchCamera),
              item(
                Icons.record_voice_over_rounded,
                tr('Magic voice', 'Magic voice'),
                c.voiceFx == 'none' ? tr('Mazedaar awaazein', 'Fun voices') : VoiceFx.label(c.voiceFx),
                () => pickVoiceFx(context, c.voiceFx, cm.setVoiceFx),
                on: c.voiceFx != 'none',
              ),
              const SizedBox(height: 8),
            ]),
          );
        },
      );
}

/// "You are sharing your screen", with a way to stop.
class _ShareBanner extends StatelessWidget {
  final VoidCallback onStop;
  const _ShareBanner({required this.onStop});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(color: Brand.crimson, borderRadius: BorderRadius.circular(24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.screen_share_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(tr('Aap apni screen share kar rahe hain', 'You are sharing your screen'),
                overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Brand.crimson, visualDensity: VisualDensity.compact),
            onPressed: onStop,
            child: Text(tr('Band karein', 'Stop')),
          ),
        ]),
      );
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Chip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white, size: 15),
          const SizedBox(width: 6),
          Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13))),
        ]),
      );
}

/// A round icon button for the call bar (its name is read out, not shown).
class _BarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool on;
  final Color? color;
  const _BarButton({required this.icon, required this.label, required this.onTap, this.on = false, this.color});

  @override
  Widget build(BuildContext context) {
    final bg = color ?? (on ? Colors.white : Colors.white.withValues(alpha: 0.14));
    final fg = color != null ? Colors.white : (on ? Brand.charcoal : Colors.white);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox.square(dimension: 54, child: Icon(icon, color: fg, size: 26)),
          ),
        ),
      ),
    );
  }
}

/// Speaker on/off; with a headset around, a list to choose from.
class _AudioButton extends StatelessWidget {
  final CallManager calls;
  final bool compact; // icon only, for the call bar
  final VoidCallback? onUse;
  const _AudioButton({required this.calls, this.compact = false, this.onUse});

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
      context: sheetContext(context),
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
          final icon = iconFor(headset ? r : AudioRoute.speaker);
          final on = headset ? r != AudioRoute.earpiece : r == AudioRoute.speaker;
          final label = headset ? nameOf(r ?? AudioRoute.speaker) : tr('Speaker', 'Speaker');
          void tap() {
            onUse?.call();
            headset ? _pick(context) : calls.toggleSpeaker();
          }

          return compact
              ? _BarButton(icon: icon, on: on, label: label, onTap: tap)
              : _RoundButton(icon: icon, on: on, label: label, onTap: tap);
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
  static const wide = false;
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.on = false,
    this.size = 58,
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
    context: sheetContext(context),
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Magic voice', 'Magic voice'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(tr('Sirf mazay ke liye. "Aurat (AI)" sab se qudrati hai; slow phone par us ki jagah aam "Aurat" chalti hai.', 'Just for fun. "Woman (AI)" is the most natural; slow phones use the plain "Woman" instead.'),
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

/// A navigator of its own for a screen drawn above the app's navigator (a
/// call), so menus and sheets it opens show on top of it, not underneath.
class OverlayHost extends StatelessWidget {
  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;
  const OverlayHost({super.key, required this.child, this.navigatorKey});

  @override
  // Without a scope of its own it takes the app navigator's page animations
  // over, and after the call the app's next page or menu stays invisible.
  Widget build(BuildContext context) => HeroControllerScope.none(
        child: Navigator(
          key: navigatorKey,
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (context, _, _) => child,
            transitionDuration: Duration.zero,
          ),
        ),
      );
}

/// A sheet opened from a call uses the call's own navigator ([OverlayHost]);
/// without one, the app's navigator.
BuildContext sheetContext(BuildContext context) =>
    Navigator.maybeOf(context) != null ? context : (MascotHub.navigator.currentContext ?? context);
