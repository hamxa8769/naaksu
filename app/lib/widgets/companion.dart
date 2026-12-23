import 'dart:async';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../data/session.dart';
import '../l10n.dart';
import '../theme.dart';
import 'mascot.dart';
import 'mascot_talk.dart';
import 'mascot_voice.dart';

/// Where the person is in the app, so the mascot knows what to explain.
class MascotHub {
  static final topic = ValueNotifier('chats');
  static final shown = ValueNotifier(true); // the person may hide him
  /// The app's navigator, for his dialogs. A new one for each signed-in
  /// session ([keyFor]), so signing in starts a fresh navigator.
  static GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
  static final _keys = Expando<GlobalKey<NavigatorState>>();
  static GlobalKey<NavigatorState> keyFor(Object session) => navigator = _keys[session] ??= GlobalKey<NavigatorState>();
  static const _storage = FlutterSecureStorage();

  static Future<void> load() async {
    try {
      shown.value = await _storage.read(key: 'naaksu.prefs.companion') != 'off';
    } catch (_) {}
  }

  static Future<void> setShown(bool on) async {
    shown.value = on;
    try {
      await _storage.write(key: 'naaksu.prefs.companion', value: on ? 'on' : 'off');
    } catch (_) {}
  }

  /// Screens where he steps aside (the message box or a call needs the room).
  static bool hiddenOn(String t) => t == 'chat' || t == 'call' || t == 'camera' || t == 'signup';
}

/// Marks a screen for the mascot while it is open.
class GuideTopic extends StatefulWidget {
  final String topic;
  final Widget child;
  const GuideTopic({super.key, required this.topic, required this.child});

  @override
  State<GuideTopic> createState() => _GuideTopicState();
}

class _GuideTopicState extends State<GuideTopic> {
  String? _before;

  @override
  void initState() {
    super.initState();
    _before = MascotHub.topic.value;
    // After this frame: the screen below may still be setting its own topic.
    WidgetsBinding.instance.addPostFrameCallback((_) => MascotHub.topic.value = widget.topic);
  }

  @override
  void didUpdateWidget(GuideTopic old) {
    super.didUpdateWidget(old);
    if (old.topic != widget.topic) MascotHub.topic.value = widget.topic;
  }

  @override
  void dispose() {
    final back = _before;
    if (back != null && MascotHub.topic.value == widget.topic) {
      WidgetsBinding.instance.addPostFrameCallback((_) => MascotHub.topic.value = back);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What he says about each screen.
String guideTip(String topic) => switch (topic) {
      'chats' => tr('Yeh aap ki chats hain. Neeche + se nayi chat, kisi chat ko daba kar rakhein to archive ya mute. Kisi ki tasveer par tap karein to bari dikhegi!',
          'These are your chats. + below starts a new one; hold a chat to archive or mute it. Tap someone\'s picture to see it big!'),
      'updates' => tr('Yahan status hain: tasveer ya likha hua, 24 ghante ke liye. Kaun dekhe, woh bhi aap tay karein.', 'Status lives here: a photo or text for 24 hours. You choose who sees it.'),
      'calls' => tr('Aap ki calls. Call ke dauran speaker, Bluetooth, screen share aur magic voice bhi hai!', 'Your calls. During a call you get speaker, Bluetooth, screen sharing and even magic voice!'),
      'agent' => tr('Yeh agent hai: kaam karne se pehle hamesha aap se poochta hai.', 'This is the agent: it always asks you before it does anything.'),
      'settings' => tr('Settings: account, privacy, chats, notifications aur storage. Kuch dhoondna ho to mujh se pooch lein!', 'Settings: account, privacy, chats, notifications and storage. Ask me if you\'re looking for something!'),
      'account' => tr('Account: naam, about, number ya email badlein, aur two-step PIN lagayein.', 'Account: change your name, about, number or email, and set a two-step PIN.'),
      'privacy' => tr('Privacy: last seen, tasveer, double aur neeli ticks yahan se. Kisi ek chat ke liye alag chahiye to us chat ki info mein jayein.',
          'Privacy: last seen, photo, double and blue ticks. To set one chat differently, open that chat\'s info.'),
      'chat_settings' => tr('Chats ki settings: theme, likhai ka size, Enter se bhejna aur backup.', 'Chat settings: theme, text size, Enter to send and backup.'),
      'notifications' => tr('Notifications: message ka text dikhana ya chhupana, aur awaazein.', 'Notifications: show or hide message text, and sounds.'),
      'storage' => tr('Storage: kya kitni jagah le raha hai, aur kya khud download ho.', 'Storage: what takes space, and what downloads by itself.'),
      'help' => tr('Madad: yahan se update check karein. Aur mujh se to kabhi bhi pooch sakte hain!', 'Help: check for updates here. And you can always ask me!'),
      'contact' => tr('Contact info: yahan "Is chat ki privacy" se is shakhs ke liye ticks aur last seen alag set karein.', 'Contact info: "Privacy for this chat" sets ticks and last seen for this person only.'),
      'group' => tr('Group info: members, admins, invite link aur kaun likh sake.', 'Group info: members, admins, invite link and who may send.'),
      _ => tr('Main Naaksu hoon! Mic daba kar mujh se kuch bhi poochein.', 'I\'m Naaksu! Tap the mic and ask me anything.'),
    };

/// Above every screen (signed in): the mascot strolls along the bottom and
/// clowns around. Tap him and he stops, faces you and explains the screen;
/// the mic starts a voice conversation. Quiet for 15 seconds, he wanders
/// off again. Opening a screen for the first time, he says what it is.
class MascotCompanion extends StatefulWidget {
  final Widget child;
  const MascotCompanion({super.key, required this.child});

  @override
  State<MascotCompanion> createState() => _MascotCompanionState();
}

enum _Antic { none, wave, jump, sword, look, spin }

class _MascotCompanionState extends State<MascotCompanion> with TickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(seconds: 600));
  late final AnimationController _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));
  MascotTalk? _talk;
  final _rnd = Random();
  Timer? _blinkTimer, _idle;

  double _last = 0;
  double _x = 40, _targetX = 40;
  double _facing = 1;
  double _pauseUntil = 0;
  _Antic _antic = _Antic.none;
  double _anticStart = 0;
  bool _attending = false; // stopped, bubble open
  String _tip = '';
  final _seen = <String>{}; // screens he has already explained

  double get _now => _clock.value * 600;
  bool get _still => NaaksuGuide.still;

  @override
  void initState() {
    super.initState();
    if (!_still) {
      _clock.repeat();
      _scheduleBlink();
    }
    MascotHub.topic.addListener(_topicChanged);
    _seen.add(MascotHub.topic.value);
  }

  @override
  void dispose() {
    MascotHub.topic.removeListener(_topicChanged);
    _blinkTimer?.cancel();
    _idle?.cancel();
    _talk?.dispose();
    _clock.dispose();
    _blink.dispose();
    super.dispose();
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 1800 + _rnd.nextInt(3500)), () async {
      if (!mounted) return;
      await _blink.forward(from: 0);
      if (!mounted) return;
      await _blink.reverse();
      _scheduleBlink();
    });
  }

  /// A screen opened: the first time, he pops up and says what it is.
  void _topicChanged() {
    final t = MascotHub.topic.value;
    if (MascotHub.hiddenOn(t)) {
      _talk?.stop();
      if (_attending) setState(() => _attending = false);
      return;
    }
    if (_seen.add(t) && !(_talk?.active ?? false)) _attend(guideTip(t), quietAfter: const Duration(seconds: 8));
  }

  /// Stop, face the person and show [tip]. Wanders off after [quietAfter]
  /// with nothing touched.
  void _attend(String tip, {Duration quietAfter = const Duration(seconds: 15)}) {
    setState(() {
      _attending = true;
      _tip = tip;
      _facing = 1;
      _antic = _Antic.jump;
      _anticStart = _now;
    });
    _touch(quietAfter);
  }

  void _touch([Duration quietAfter = const Duration(seconds: 15)]) {
    _idle?.cancel();
    _idle = Timer(quietAfter, () {
      if (!mounted || (_talk?.active ?? false)) return;
      setState(() => _attending = false);
      _pauseUntil = 0;
    });
  }

  void _tapped() {
    if (_attending) {
      _touch();
      setState(() {
        _antic = _Antic.jump;
        _anticStart = _now;
      });
    } else {
      _attend(guideTip(MascotHub.topic.value));
    }
  }

  Future<void> _hold() async {
    final ctx = MascotHub.navigator.currentContext;
    if (ctx == null) return;
    final hide = await showModalBottomSheet<bool>(
      context: ctx,
      builder: (c) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.visibility_off_rounded),
          title: Text(tr('Naaksu ko chhupa dein', 'Hide Naaksu')),
          subtitle: Text(tr('Settings → Chats mein wapas la sakte hain', 'Bring him back in Settings → Chats')),
          onTap: () => Navigator.pop(c, true),
        ),
      ),
    );
    if (hide == true) {
      await _talk?.stop();
      await MascotHub.setShown(false);
    }
  }

  Future<void> _toggleTalk() async {
    final t = _talk ??= MascotTalk(Services.of(context).api, () => MascotHub.topic.value);
    if (t.active) {
      await t.stop();
      _touch();
      return;
    }
    if (!await _consented()) return;
    _idle?.cancel();
    setState(() => _attending = true);
    await t.start();
    if (mounted) _touch();
  }

  /// The first time: say plainly where the voice goes.
  Future<bool> _consented() async {
    const key = 'naaksu.prefs.companionTalk';
    const storage = FlutterSecureStorage();
    try {
      if (await storage.read(key: key) == 'yes') return true;
    } catch (_) {}
    final ctx = MascotHub.navigator.currentContext;
    if (ctx == null || !ctx.mounted) return false;
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (c) => AlertDialog(
        title: Text(tr('Naaksu se awaaz mein baat', 'Talk to Naaksu')),
        content: Text(tr(
            'Aap ki awaaz Naaksu ke server ke zariye Google Gemini ko jayegi, taake woh samajh kar jawab de sake. Yeh baat-cheet save nahi hoti. Aap ke messages isay nahi bheje jaate.',
            'Your voice goes through the Naaksu server to Google Gemini so it can understand and answer. The conversation is not saved. Your messages are not sent.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Rehne dein', 'Not now'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Theek hai', 'OK'))),
        ],
      ),
    );
    if (ok == true) {
      try {
        await storage.write(key: key, value: 'yes');
      } catch (_) {}
    }
    return ok == true;
  }

  /// Moves him one frame on and returns the pose to draw.
  MascotPose _pose(double width) {
    final t = _now;
    var dt = t - _last;
    if (dt < 0 || dt > 0.2) dt = 0.016;
    _last = t;
    final maxX = max(20.0, min(width * 0.6, 320.0));
    final talk = _talk;
    final busy = _attending || (talk?.active ?? false);

    var walking = false;
    if (!busy) {
      if (t >= _pauseUntil) {
        final d = _targetX - _x;
        if (d.abs() < 2) {
          // Arrived: clown around for a bit, then pick a new spot.
          _pauseUntil = t + 2 + _rnd.nextDouble() * 3;
          _antic = _Antic.values[1 + _rnd.nextInt(_Antic.values.length - 1)];
          _anticStart = t;
          _targetX = 10 + _rnd.nextDouble() * (maxX - 10);
        } else {
          final step = min(d.abs(), 55 * dt);
          _x += step * d.sign;
          _facing = d.sign;
          walking = true;
        }
      }
    } else {
      _facing = 1;
    }
    _x = _x.clamp(0, maxX);

    final a = t - _anticStart;
    final antic = a < 2.2 ? _antic : _Antic.none;
    final talking = talk?.state.value == TalkState.speaking;
    final listening = talk?.state.value == TalkState.listening;
    return MascotPose(
      walking: walking,
      walk: t * 12,
      wave: antic == _Antic.wave ? sin(min(1, a / 1.6) * pi) * 1.2 : 0,
      wavePhase: t * 14,
      blink: _blink.value,
      talk: talking ? sin(t * 22).abs() * 0.8 + 0.2 : 0,
      bob: sin(t * 2.6) - (antic == _Antic.jump && a < 0.5 ? sin(a / 0.5 * pi) * 6 : 0),
      lookX: antic == _Antic.look ? sin(a * 4) : (busy ? 0.2 : _facing * 0.5),
      lookY: busy ? -0.3 : 0,
      sword: antic == _Antic.sword ? sin(min(1, a / 2) * pi) : (listening ? 0 : 0),
      facing: antic == _Antic.spin && a < 0.8 ? (sin(a * 12) >= 0 ? 1 : -1) : _facing,
      surprise: listening ? 0.6 + (talk?.level.value ?? 0) * 0.4 : 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: MascotHub.shown,
      builder: (context, shown, _) => ValueListenableBuilder<String>(
        valueListenable: MascotHub.topic,
        builder: (context, topic, _) {
          final visible = shown && !MascotHub.hiddenOn(topic) && !_still;
          return Stack(children: [
            widget.child,
            if (visible) Positioned.fill(child: _companion(context)),
          ]);
        },
      ),
    );
  }

  Widget _companion(BuildContext context) {
    final mq = MediaQuery.of(context);
    const size = 64.0;
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: Listenable.merge([_clock, _blink, if (_talk != null) _talk!.state, if (_talk != null) _talk!.line, MascotVoice.enabled]),
        builder: (context, _) {
          final pose = _pose(box.maxWidth);
          final talk = _talk;
          final talking = talk?.active ?? false;
          final text = talking && talk!.line.value.isNotEmpty ? talk.line.value : _tip;
          final bottom = mq.padding.bottom + 88;
          return Stack(clipBehavior: Clip.none, children: [
            if (_attending || talking)
              Positioned(
                left: box.maxWidth >= 900 ? 84 : 12,
                right: 12,
                bottom: bottom + size + 6,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: _CompanionBubble(
                      text: text,
                      talkState: talk?.state.value ?? TalkState.off,
                      level: talk?.level.value ?? 0,
                      onMic: _toggleTalk,
                      onClose: () {
                        _talk?.stop();
                        setState(() => _attending = false);
                        _pauseUntil = 0;
                      },
                    ),
                  ),
                ),
              ),
            Positioned(
              // On a computer, clear of the navigation rail.
              left: (box.maxWidth >= 900 ? 84 : 8) + _x,
              bottom: bottom,
              child: GestureDetector(
                onTap: _tapped,
                onLongPress: _hold,
                child: SizedBox(width: size * 100 / 120, height: size, child: CustomPaint(painter: MascotPainter(pose))),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// His speech bubble, with a mic (talk) and a close button.
class _CompanionBubble extends StatelessWidget {
  final String text;
  final TalkState talkState;
  final double level;
  final VoidCallback onMic, onClose;
  const _CompanionBubble({required this.text, required this.talkState, required this.level, required this.onMic, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF2B2D3A) : Colors.white;
    final fg = dark ? Colors.white : Brand.charcoal;
    final listening = talkState == TalkState.listening;
    final busy = talkState != TalkState.off;
    return Material(
      color: bg,
      elevation: 6,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Text(text, style: TextStyle(color: fg, fontSize: 14, height: 1.35, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 6),
          // The mic: tap to talk; it glows with your voice while listening.
          GestureDetector(
            onTap: onMic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: busy ? Brand.crimson : Brand.crimson.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                boxShadow: [if (listening) BoxShadow(color: Brand.crimson.withValues(alpha: 0.5), blurRadius: 6 + level * 18, spreadRadius: level * 6)],
              ),
              child: Icon(
                  busy
                      ? (talkState == TalkState.thinking ? Icons.more_horiz_rounded : Icons.stop_rounded)
                      : Icons.mic_rounded,
                  color: busy ? Colors.white : Brand.crimson,
                  size: 22),
            ),
          ),
          GestureDetector(
            onTap: onClose,
            child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 18, color: fg.withValues(alpha: 0.6))),
          ),
        ]),
      ),
    );
  }
}

/// Screens tell the mascot what they are with [MascotTopics.at] in their
/// build; this observer switches the topic back when a screen closes.
class MascotTopics extends NavigatorObserver {
  static final _byRoute = Expando<String>();

  /// Call at the top of a screen's build.
  static void at(BuildContext context, String topic) {
    final r = ModalRoute.of(context);
    if (r == null) return;
    _byRoute[r] = topic;
    if (r.isCurrent && MascotHub.topic.value != topic) _set(topic);
  }

  static void _set(String t) => WidgetsBinding.instance.addPostFrameCallback((_) => MascotHub.topic.value = t);

  void _apply(Route<dynamic>? r) {
    final t = r == null ? null : _byRoute[r];
    if (t != null) _set(t);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _apply(previousRoute);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _apply(previousRoute);
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _apply(route);
}
