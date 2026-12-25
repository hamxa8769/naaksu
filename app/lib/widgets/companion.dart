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
import 'wide_frame.dart';

/// Where the person is in the app, so the mascot knows what to explain.
class MascotHub {
  static final topic = ValueNotifier('chats');
  static final shown = ValueNotifier(true); // the person may hide him
  static final covered = ValueNotifier(false); // a dialog, menu or sheet is open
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
      'tasks' => tr('Yahan mujhe kaam dein: main waqt par yaad dilaunga, ya khud kar ke bataunga!', 'Give me tasks here: I will remind you on time, or do them and report back!'),
      _ => tr('Main Naaksu hoon! Mic daba kar mujh se kuch bhi poochein.', 'I\'m Naaksu! Tap the mic and ask me anything.'),
    };

/// Something on screen Naaksu can use: he stands on it, jumps to it, or
/// points at it when he explains. Wrap the widget and give it a name.
class MascotPerch extends StatefulWidget {
  final String id;
  final Widget child;
  const MascotPerch({super.key, required this.id, required this.child});

  static final _all = <String, List<_MascotPerchState>>{};

  /// Where [id] is now, or null when it is not on the screen in front.
  static Rect? rectOf(String id, Size screen) {
    for (final s in (_all[id] ?? const <_MascotPerchState>[]).reversed) {
      if (!s.mounted || !(ModalRoute.of(s.context)?.isCurrent ?? true)) continue;
      final box = s.context.findRenderObject();
      if (box is! RenderBox || !box.hasSize || !box.attached) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.width > 8 && r.left >= -4 && r.right <= screen.width + 4 && r.top >= 0 && r.top < screen.height) return r;
    }
    return null;
  }

  @override
  State<MascotPerch> createState() => _MascotPerchState();
}

class _MascotPerchState extends State<MascotPerch> {
  @override
  void initState() {
    super.initState();
    (MascotPerch._all[widget.id] ??= []).add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.of(context); // so rectOf may ask without registering later
  }

  @override
  void dispose() {
    MascotPerch._all[widget.id]?.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

enum _Move { none, walk, leap, rope, wall }

enum _Antic { none, wave, jump, sword, look, stretch, spin }

/// Above every screen (signed in): Naaksu lives in the app. He strolls along
/// the bottom, leaps onto buttons, swings across on a rope, runs up the edge
/// of the screen, peeks in from the side, watches your finger, and leans
/// into your scrolling. Tap him and he turns to you, explains the screen and
/// points at what matters; the mic starts a voice conversation. Left alone
/// long enough he sits down and sleeps (and then costs no battery).
class MascotCompanion extends StatefulWidget {
  final Widget child;
  const MascotCompanion({super.key, required this.child});

  /// Fixed in tests, so his wandering is the same every time.
  static int? seed;

  @override
  State<MascotCompanion> createState() => _MascotCompanionState();
}

class _MascotCompanionState extends State<MascotCompanion> with TickerProviderStateMixin {
  static const _size = 78.0; // his height on screen
  static const _feet = 113 / 120; // where his feet are in the picture

  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(seconds: 600));
  late final AnimationController _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));
  MascotTalk? _talk;
  final _rnd = Random(MascotCompanion.seed);
  Timer? _blinkTimer, _idle, _nap;

  Size _screen = Size.zero;
  double _ground = 0;
  bool _placed = false;

  // Where he is (his feet) and how he is getting somewhere.
  Offset _pos = Offset.zero;
  _Move _move = _Move.none;
  Offset _from = Offset.zero, _to = Offset.zero;
  double _t0 = 0, _dur = 1;
  bool _running = false, _flip = false;
  int _wallSide = 1;
  String? _perch; // standing on this, or null for the ground
  String? _goingTo;
  double _perchX = 0.5; // how far along it, 0 to 1
  bool _peeking = false;

  double _last = 0, _until = 0;
  double _yaw = 0, _sway = 0, _lift = 0, _crouch = 0, _sit = 0, _surprise = 0, _lookX = 0, _lookY = 0;
  double _wantSit = 0, _landed = -9, _scroll = 0;
  Offset? _eyesOn;
  double _eyesUntil = -9;
  _Antic _antic = _Antic.none;
  double _anticAt = -9;

  bool _asleep = false;
  bool _attending = false;
  double _pointUntil = -9;
  String _tip = '';
  final _seen = <String>{};

  double get _now => _clock.value * 600;
  bool get _still => NaaksuGuide.still;

  /// The phone is set to show no animations (battery saver does this too):
  /// he stands still, and moves only while you talk to him.
  bool _calm = false;
  bool get _busy => _attending || (_talk?.active ?? false);

  @override
  void initState() {
    super.initState();
    MascotHub.topic.addListener(_topicChanged);
    MascotHub.shown.addListener(_visibility);
    MascotHub.covered.addListener(_visibility);
    _seen.add(MascotHub.topic.value);
    if (!_still) {
      _scheduleBlink();
      _visibility();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (calm == _calm) return;
    _calm = calm;
    _visibility();
  }

  @override
  void dispose() {
    MascotHub.topic.removeListener(_topicChanged);
    MascotHub.shown.removeListener(_visibility);
    MascotHub.covered.removeListener(_visibility);
    _blinkTimer?.cancel();
    _idle?.cancel();
    _nap?.cancel();
    _talk?.dispose();
    _clock.dispose();
    _blink.dispose();
    super.dispose();
  }

  bool get _visible => MascotHub.shown.value && !MascotHub.covered.value && !MascotHub.hiddenOn(MascotHub.topic.value) && !_still;

  /// The clock runs only while he can be seen and is awake.
  void _visibility() {
    if (_visible && (!_calm || _busy)) {
      _wake();
    } else {
      _nap?.cancel();
      _clock.stop();
    }
  }

  void _wake({bool spokenTo = false}) {
    if (!mounted || !_visible || (_calm && !spokenTo && !_busy)) return;
    if (_asleep) {
      _asleep = false;
      _wantSit = 0;
      _do(_Antic.stretch);
      _until = _now + 2;
    }
    if (!_clock.isAnimating) {
      _last = _now;
      _clock.repeat();
    }
    _nap?.cancel();
    _nap = Timer(Duration(seconds: _calm ? 10 : 75), _dozeOff);
  }

  void _dozeOff() {
    if (!mounted || _busy || _move != _Move.none) {
      _nap = Timer(const Duration(seconds: 5), _dozeOff);
      return;
    }
    _asleep = true;
    _peeking = false;
    _wantSit = 1;
    // Settle down first, then stop drawing until something happens.
    _nap = Timer(const Duration(seconds: 3), () {
      if (_asleep && mounted) _clock.stop();
    });
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 1800 + _rnd.nextInt(3500)), () async {
      if (!mounted) return;
      if (_clock.isAnimating) {
        await _blink.forward(from: 0);
        if (!mounted) return;
        await _blink.reverse();
      }
      _scheduleBlink();
    });
  }

  void _do(_Antic a) {
    _antic = a;
    _anticAt = _now;
  }

  // ---------------- being spoken to ----------------

  void _topicChanged() {
    final t = MascotHub.topic.value;
    _visibility();
    if (MascotHub.hiddenOn(t)) {
      _talk?.stop();
      if (_attending) setState(() => _attending = false);
      return;
    }
    if (mounted) setState(() {});
    if (_seen.add(t) && !(_talk?.active ?? false)) _attend(guideTip(t), quietAfter: const Duration(seconds: 4));
  }

  // What he says goes away soon: it covers the screen.
  static const _quiet = Duration(seconds: 6);

  void _attend(String tip, {Duration quietAfter = _quiet}) {
    _wake(spokenTo: true);
    setState(() {
      _attending = true;
      _tip = tip;
      _peeking = false;
      _wantSit = 0;
      _do(_Antic.jump);
      _pointUntil = _now + 4;
    });
    _touch(quietAfter);
  }

  void _touch([Duration quietAfter = _quiet]) {
    _idle?.cancel();
    _idle = Timer(quietAfter, () {
      if (!mounted || (_talk?.active ?? false)) return;
      setState(() => _attending = false);
      _until = 0;
    });
  }

  void _tapped() {
    if (_move == _Move.leap || _move == _Move.rope) return;
    _wake();
    if (_attending) {
      _touch();
      _do(_Antic.values[1 + _rnd.nextInt(_Antic.values.length - 1)]);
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

  // ---------------- getting about ----------------

  static const _perches = ['new_chat', 'filters', 'photo', 'model'];

  double get _bubbleMinX => twoPane(_screen) ? 104 : 12;
  double get _minX => twoPane(_screen) ? 110 : 34;
  double get _maxX {
    final most = twoPane(_screen) ? min(_screen.width - 40, 520.0) : _screen.width - 34;
    // On the ground he leaves the round button free; he may stand on top of it.
    final button = MascotPerch.rectOf('new_chat', _screen);
    return button == null || button.bottom < _ground - _size ? most : max(_minX + 20, min(most, button.left - 32));
  }

  /// The spot on top of a perch, or null when it is not there.
  Offset? _spot(String id) {
    final r = MascotPerch.rectOf(id, _screen);
    if (r == null || r.top < _size * 0.75) return null;
    return Offset((r.left + r.width * _perchX).clamp(_minX - 14, _screen.width - 24), r.top + 3);
  }

  void _go(_Move m, Offset to, {String? perch, bool run = false}) {
    _from = _pos;
    _to = to;
    _goingTo = perch;
    _perch = null;
    _peeking = false;
    _wantSit = 0;
    _running = run;
    _move = m;
    _t0 = _now;
    final d = (to - _pos).distance;
    _dur = switch (m) {
      _Move.walk => max(0.2, d / (run ? 170 : 62)),
      _Move.leap => 0.5 + d / 620,
      _Move.rope => 0.45 + d / 480,
      _ => max(0.4, d / 230),
    };
    _flip = m == _Move.leap && d > 110 && _rnd.nextBool();
  }

  /// Leaps to a near spot, swings on a rope to a far one: up, down or across.
  void _reach(Offset to, {String? perch}) => _go((to - _pos).distance < 300 ? _Move.leap : _Move.rope, to, perch: perch);

  void _whatNext() {
    if (_perch != null || _pos.dy < _ground - 6 || _peeking) {
      // Come back down, or straight on to somewhere else.
      if (_rnd.nextDouble() < 0.3 && !_peeking) {
        final other = _pickPerch();
        if (other != null) return _reach(other.$2, perch: other.$1);
      }
      final x = _minX + _rnd.nextDouble() * (_maxX - _minX);
      return _peeking ? _go(_Move.walk, Offset(_maxX - 10, _ground), run: true) : _reach(Offset(x, _ground));
    }
    final dice = _rnd.nextDouble();
    if (dice < 0.45) {
      final p = _pickPerch();
      if (p != null) return _reach(p.$2, perch: p.$1);
    }
    if (dice < 0.58 && !twoPane(_screen)) {
      // Up the side of the screen.
      _wallSide = _pos.dx > _screen.width / 2 ? 1 : -1;
      final x = _wallSide > 0 ? _screen.width - 2 : 2.0;
      if ((_pos.dx - x).abs() > 60) return _go(_Move.walk, Offset(_wallSide > 0 ? _maxX : _minX, _ground), run: true);
      _pos = Offset(x, _ground - 10);
      return _go(_Move.wall, Offset(x, _screen.height * (0.30 + _rnd.nextDouble() * 0.25)));
    }
    if (dice < 0.68 && !twoPane(_screen)) {
      _go(_Move.walk, Offset(_screen.width + 10, _ground - 30 - _rnd.nextDouble() * 60), run: true);
      _pos = _from = Offset(_screen.width + 60, _to.dy);
      _dur = 0.6;
      _peeking = true;
      return;
    }
    if (dice < 0.76) {
      _wantSit = 1;
      _until = _now + 5 + _rnd.nextDouble() * 4;
      return;
    }
    _go(_Move.walk, Offset(_minX + _rnd.nextDouble() * (_maxX - _minX), _ground), run: _rnd.nextDouble() < 0.3);
  }

  (String, Offset)? _pickPerch() {
    for (final id in [..._perches]..shuffle(_rnd)) {
      if (id == _perch) continue;
      _perchX = id == 'filters' ? 0.12 + _rnd.nextDouble() * 0.4 : 0.5;
      final s = _spot(id);
      if (s != null) return (id, s);
    }
    return null;
  }

  void _arrived() {
    final wall = _move == _Move.wall;
    _move = _Move.none;
    if (wall) return _reach(Offset(_screen.width / 2 + (_rnd.nextDouble() - 0.5) * _screen.width * 0.5, _ground)); // push off the wall
    _landed = _now;
    _perch = _goingTo;
    _until = _now + 1.6 + _rnd.nextDouble() * 2.4;
    if (_perch != null) {
      _wantSit = _rnd.nextDouble() < 0.55 ? 1 : 0;
      _until += 3;
    }
    if (_wantSit == 0 && !_peeking) _do(_Antic.values[1 + _rnd.nextInt(_Antic.values.length - 1)]);
    if (_peeking) _do(_Antic.wave);
  }

  static double _to1(double from, double to, double dt, double speed) => from + (to - from) * min(1.0, dt * speed);

  /// Moves him one frame on.
  ({MascotPose pose, double turn}) _frame() {
    final t = _now;
    var dt = t - _last;
    if (dt < 0 || dt > 0.2) dt = 0.016;
    _last = t;
    final before = _pos;

    if (!_placed) {
      _placed = true;
      _pos = Offset(_minX + 10, _ground);
      _until = t + 1.5;
    }

    var air = 0.0, turn = 0.0, squat = 0.0;
    if (_move != _Move.none) {
      final raw = (t - _t0) / _dur;
      final wind = _move == _Move.leap ? 0.18 : 0.0; // gathers himself before a jump
      final u = ((t - _t0 - wind) / _dur).clamp(0.0, 1.0);
      // Keep aiming at a perch that moves (the list scrolls, a page slides in).
      if (_goingTo != null) _to = _spot(_goingTo!) ?? _to;
      switch (_move) {
        case _Move.walk || _Move.wall:
          _pos = Offset.lerp(_from, _to, raw.clamp(0, 1))!;
          if (_move == _Move.wall) turn = -_wallSide * pi / 2;
        case _Move.leap:
          if (t - _t0 < wind) {
            squat = 1;
          } else {
            final high = 34 + (_to - _from).distance * 0.22 + max(0.0, _from.dy - _to.dy) * 0.12;
            _pos = Offset.lerp(_from, _to, Curves.easeInOutSine.transform(u))! - Offset(0, sin(u * pi) * high);
            air = sin(u * pi).clamp(0.0, 1.0);
            if (_flip) turn = (_to.dx >= _from.dx ? 1 : -1) * 2 * pi * Curves.easeInOut.transform(u);
          }
        case _Move.rope:
          final e = Curves.easeInOutCubic.transform(u);
          _pos = Offset.lerp(_from, _to, e)! + Offset(0, sin(e * pi) * 46);
          air = sin(u * pi).clamp(0.0, 1.0);
          turn = (_to.dx - _from.dx).sign * sin(u * pi) * 0.35;
        case _Move.none:
      }
      if (raw - wind / _dur >= 1) _arrived();
    } else {
      final on = _perch;
      if (on != null) {
        final s = _spot(on);
        s == null ? _go(_Move.leap, Offset(_pos.dx.clamp(_minX, _maxX), _ground)) : _pos = s;
      } else if (!_peeking) {
        _pos = Offset(_pos.dx, _ground); // the ground moves when the page changes
        if (_pos.dx > _maxX + 4) _go(_Move.walk, Offset(_maxX, _ground), run: true);
      }
      if (!_busy && !_asleep && !_calm && t >= _until && _move == _Move.none) _whatNext();
    }

    // What the movement does to the rest of him.
    final v = (_pos - before) / max(dt, 0.001);
    final fast = v.distance;
    final moving = _move == _Move.walk || _move == _Move.wall;
    _scroll = _to1(_scroll, 0, dt, 5);
    _sway = _to1(_sway, moving && _move == _Move.wall ? -_wallSide * 0.9 : (-v.dx / 260).clamp(-1.0, 1.0), dt, 7);
    _lift = _to1(_lift, (fast / 420 + _scroll.abs() * 0.8).clamp(0.0, 1.0), dt, 6);
    _crouch = _to1(_crouch, max(squat, t - _landed < 0.16 ? 1.0 : 0.0), dt, 16);
    _sit = _to1(_sit, _move == _Move.none ? _wantSit : 0, dt, 6);

    final dir = _move == _Move.wall ? _wallSide.toDouble() : (_to.dx - _from.dx).sign;
    final wantYaw = _peeking && _move == _Move.none
        ? -0.75
        : _move == _Move.none || _busy
            ? (_antic == _Antic.spin && t - _anticAt < 0.9 ? _yaw + 12 * dt * 9 : 0.12)
            : dir * (moving ? 1.25 : 0.9);
    if (_antic == _Antic.spin && t - _anticAt < 0.9 && _move == _Move.none) {
      _yaw = (t - _anticAt) / 0.9 * 2 * pi;
    } else {
      if (_yaw > pi) _yaw -= 2 * pi;
      _yaw = _to1(_yaw, wantYaw, dt, 9);
    }

    // Eyes: your finger or mouse, what he points at, or just about.
    final head = _pos - const Offset(0, _size * 0.66);
    final point = t < _pointUntil && _move == _Move.none ? _anchor() : null;
    final target = point ?? (t < _eyesUntil ? _eyesOn : null);
    var lx = sin(t * 0.7) * 0.35, ly = 0.0;
    if (target != null) {
      final d = target - head;
      final pull = min(1.0, d.distance / 90);
      lx = d.dx / max(d.distance, 1) * pull;
      ly = d.dy / max(d.distance, 1) * pull;
    } else if (_move == _Move.leap || _move == _Move.rope) {
      ly = v.dy.sign * 0.5;
    }
    _lookX = _to1(_lookX, lx, dt, 9);
    _lookY = _to1(_lookY, ly, dt, 9);

    final talk = _talk;
    final listening = talk?.state.value == TalkState.listening;
    _surprise = _to1(_surprise, listening ? 0.5 + (talk?.level.value ?? 0) * 0.5 : (_scroll.abs() > 0.8 ? 0.8 : 0), dt, 10);

    final a = t - _anticAt;
    final antic = _move == _Move.none && a < 2.2 ? _antic : _Antic.none;
    if (antic == _Antic.look) _lookX = sin(a * 4);
    final hop = antic == _Antic.jump && a < 0.6 ? sin(a / 0.6 * pi) : 0.0;
    if (hop > 0) air = max(air, hop * 0.5);
    _hop = hop * 22;

    Offset? aim = point == null ? null : point - (_pos - const Offset(0, _size * 0.45));
    if (_move == _Move.rope) aim = _ropeEnd - (_pos - const Offset(0, _size * 0.45));

    return (
      turn: turn,
      pose: MascotPose(
        walking: moving,
        walk: t * (_running || _move == _Move.wall ? 15 : 8.5),
        run: _running || _move == _Move.wall ? 1 : 0,
        wave: antic == _Antic.wave ? sin(min(1, a / 1.8) * pi) * 1.3 : 0,
        wavePhase: t * 14,
        blink: _blink.value,
        talk: talk?.state.value == TalkState.speaking ? sin(t * 22).abs() * 0.8 + 0.2 : 0,
        bob: sin(t * 2.4),
        lookX: _lookX,
        lookY: _lookY,
        sword: antic == _Antic.sword ? sin(min(1, a / 2) * pi) : 0,
        slash: antic == _Antic.sword && a > 0.5 && a < 1.5 ? (a - 0.5).clamp(0.001, 1) : 0,
        yaw: _yaw,
        surprise: _surprise,
        crouch: _crouch,
        air: air,
        sit: _sit,
        sway: _sway,
        lift: _lift,
        point: aim,
        arms: antic == _Antic.stretch ? sin(min(1, a / 1.8) * pi) : (_scroll.abs() > 1.1 ? 1 : 0),
        sleep: _asleep,
        shadow: _move != _Move.wall && _move != _Move.leap && _move != _Move.rope && !_peeking,
      ),
    );
  }

  double _hop = 0;
  Offset get _ropeEnd => Offset(_to.dx + (_to.dx - _from.dx).sign * 14, min(_to.dy, _from.dy) - _size * 1.5);

  /// What he points at while explaining this screen.
  Offset? _anchor() {
    final id = const {'chats': 'new_chat', 'updates': 'new_chat', 'agent': 'model', 'settings': 'photo'}[MascotHub.topic.value];
    return id == null || id == _perch ? null : MascotPerch.rectOf(id, _screen)?.center;
  }

  void _pointer(Offset at) {
    _eyesOn = at;
    _eyesUntil = _now + 2.5;
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _pointer(e.position),
      onPointerMove: (e) => _pointer(e.position),
      onPointerHover: (e) => _pointer(e.position),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical) _scroll = (_scroll + (n.scrollDelta ?? 0) / 160).clamp(-1.5, 1.5);
          return false;
        },
        child: ListenableBuilder(
          listenable: Listenable.merge([MascotHub.shown, MascotHub.topic, MascotHub.covered]),
          builder: (context, _) => Stack(children: [
            widget.child,
            // He makes room for the keyboard.
            if (_visible && MediaQuery.viewInsetsOf(context).bottom < 80) Positioned.fill(child: _companion(context)),
          ]),
        ),
      ),
    );
  }

  Widget _companion(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_clock, _blink, if (_talk != null) _talk!.state, if (_talk != null) _talk!.line, MascotVoice.enabled]),
          builder: (context, _) {
            _screen = box.biggest;
            _ground = (MascotPerch.rectOf('nav', _screen)?.top ?? _screen.height - pad.bottom - 12) + 2;
            final f = _frame();
            const w = _size * 100 / 120;
            final talk = _talk;
            final talking = talk?.active ?? false;
            final text = talking && talk!.line.value.isNotEmpty ? talk.line.value : _tip;
            final bubbleW = min(340.0, _screen.width - 24);
            final above = _pos.dy - _size > 200;
            final still = _move == _Move.none || _move == _Move.walk;
            return Stack(clipBehavior: Clip.hardEdge, children: [
              if (_move == _Move.rope) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _RopePainter(_pos - const Offset(0, _size * 0.62), _ropeEnd)))),
              Positioned(
                left: _pos.dx - w / 2,
                top: _pos.dy - _size * _feet - _hop,
                child: IgnorePointer(
                  ignoring: !still,
                  child: GestureDetector(
                    onTap: _tapped,
                    onLongPress: _hold,
                    child: Transform.rotate(
                      angle: f.turn,
                      // On a wall he turns about his feet; in the air, about his middle.
                      alignment: _move == _Move.wall ? const Alignment(0, _feet * 2 - 1) : const Alignment(0, 0.1),
                      child: SizedBox(width: w, height: _size, child: CustomPaint(painter: MascotPainter(f.pose))),
                    ),
                  ),
                ),
              ),
              if (_asleep && _sit > 0.9)
                Positioned(left: _pos.dx + 14, top: _pos.dy - _size * 0.98, child: const IgnorePointer(child: Text('z z z', style: TextStyle(color: Brand.mint, fontSize: 12, fontWeight: FontWeight.w800)))),
              if (_attending || talking)
                Positioned(
                  // On a computer, beside the rail: its Settings button stays free.
                  left: (_pos.dx - bubbleW * 0.3).clamp(_bubbleMinX, max(_bubbleMinX, _screen.width - bubbleW - 12)),
                  width: bubbleW,
                  bottom: above ? _screen.height - _pos.dy + _size + 4 : null,
                  top: above ? null : _pos.dy + 12,
                  child: _CompanionBubble(
                    text: text,
                    talkState: talk?.state.value ?? TalkState.off,
                    level: talk?.level.value ?? 0,
                    onMic: _toggleTalk,
                    onClose: () {
                      _talk?.stop();
                      setState(() => _attending = false);
                      _until = 0;
                    },
                  ),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

class _RopePainter extends CustomPainter {
  final Offset hand, end;
  _RopePainter(this.hand, this.end);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF6B5148)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(hand, end, paint);
    canvas.drawCircle(end, 3.5, Paint()..color = Brand.crimson);
  }

  @override
  bool shouldRepaint(_RopePainter old) => old.hand != hand || old.end != end;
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

  // Dialogs, menus and sheets: he steps aside while one is open.
  static final _popups = <Route<dynamic>>{};
  void _cover(Route<dynamic>? r, bool open) {
    if (r is! PopupRoute) return;
    open ? _popups.add(r) : _popups.remove(r);
    WidgetsBinding.instance.addPostFrameCallback((_) => MascotHub.covered.value = _popups.isNotEmpty);
  }

  void _apply(Route<dynamic>? r) {
    final t = r == null ? null : _byRoute[r];
    if (t != null) _set(t);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _cover(route, false);
    _apply(previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _cover(route, false);
    _apply(previousRoute);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _cover(route, true);
    _apply(route);
  }
}
