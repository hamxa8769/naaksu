import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/db_chats.dart';
import '../data/notify.dart';
import '../data/session.dart';
import '../l10n.dart';
import 'agent.dart';

/// What the agent was asked to do later.
///
/// * A reminder is handed to the phone, which shows it on time even if the
///   app is closed.
/// * A task needs the app (it reads chats that exist only on this phone) and
///   Smart mode. If the app is closed when it is due, the phone says so, and
///   the task runs as soon as the app is opened. Sending, calling and the
///   like still wait for the person's tap, as always.
class AgentTasks {
  final AppDb db;
  final AgentController agent;
  AgentTasks(this.db, this.agent) {
    agent.tools.onSchedule = add;
    agent.tools.onCancel = remove;
  }

  Timer? _tick;
  bool _working = false;

  static const _late = Duration(hours: 24); // older one-time tasks are dropped, not run

  void start() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => unawaited(runDue()));
    unawaited(_handToPhone());
  }

  void stop() => _tick?.cancel();

  static String _title(AgentJob j) => j.reminder ? tr('Yaad-dihani', 'Reminder') : tr('Naaksu: kaam ka waqt ho gaya', 'Naaksu: time for a task');
  static String _body(AgentJob j) => j.reminder ? j.what : tr('${j.what}\nShuru karne ke liye tap karein.', '${j.what}\nTap to start.');

  Future<void> add(String what, DateTime at, String repeat, bool reminder) async {
    final j = AgentJob(id: const Uuid().v4(), what: what.trim(), at: at.millisecondsSinceEpoch, repeat: repeat, reminder: reminder);
    await db.saveJob(j);
    await Notify.scheduleTask(j.id, _title(j), _body(j), at, repeat: repeat);
  }

  /// A reminder that belongs to something (an event), so it can be moved or
  /// removed by that [id].
  Future<void> remind(String id, String what, DateTime at) async {
    final j = AgentJob(id: id, what: what, at: at.millisecondsSinceEpoch, repeat: 'none', reminder: true);
    await db.saveJob(j);
    await Notify.scheduleTask(id, _title(j), _body(j), at);
  }

  Future<void> remove(String id) async {
    await db.removeJob(id);
    await Notify.cancelTask(id);
  }

  /// Signing in again or a restored phone: the system may have lost them.
  Future<void> _handToPhone() async {
    await Notify.init();
    for (final j in await db.jobs()) {
      final at = DateTime.fromMillisecondsSinceEpoch(j.at);
      if (at.isAfter(DateTime.now())) await Notify.scheduleTask(j.id, _title(j), _body(j), at, repeat: j.repeat);
    }
  }

  /// The next time a repeating task is due, keeping its hour on the clock.
  static DateTime? next(DateTime at, String repeat, DateTime now) {
    final days = switch (repeat) { 'daily' => 1, 'weekly' => 7, _ => 0 };
    if (days == 0) return null;
    var t = at;
    while (!t.isAfter(now)) {
      t = DateTime(t.year, t.month, t.day + days, t.hour, t.minute);
    }
    return t;
  }

  Future<void> runDue() async {
    if (_working || agent.busy.value) return;
    _working = true;
    try {
      final now = DateTime.now();
      for (final j in await db.jobs()) {
        final at = DateTime.fromMillisecondsSinceEpoch(j.at);
        if (at.isAfter(now)) break; // soonest first
        // Moved on before it runs, so a failure cannot repeat it all day.
        final again = next(at, j.repeat, now);
        again == null ? await db.removeJob(j.id) : await db.saveJob(j.copyWith(at: again.millisecondsSinceEpoch));
        if (now.difference(at) > _late) continue;
        await _run(j);
      }
    } catch (e) {
      debugPrint('agent tasks: $e');
    } finally {
      _working = false;
    }
  }

  Future<void> _run(AgentJob j) async {
    if (j.reminder || AppPrefs.agentMode.value != 'smart') {
      agent.note('⏰ ${j.what}');
      // On phones the system has shown it already.
      if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) await Notify.showTask(j.id, _title(j), j.what);
      if (!j.reminder) agent.note(tr('Yeh kaam khud karne ke liye Smart mode on karein.', 'Turn on Smart mode and I can do this myself.'));
      return;
    }
    final from = agent.items.value.length;
    var asked = false;
    void watch() {
      if (asked || !agent.items.value.skip(from).any((i) => i.role == 'approval' && i.approved == null)) return;
      asked = true;
      Notify.showTask(j.id, tr('Naaksu ko aap ki ijazat chahiye', 'Naaksu needs your OK'), j.what);
    }

    agent.items.addListener(watch);
    try {
      await agent.send(tr('(Tay shuda kaam) ${j.what}', '(Scheduled task) ${j.what}'), smart: true);
    } finally {
      agent.items.removeListener(watch);
    }
    final said = agent.items.value.skip(from).where((i) => i.role == 'assistant' || i.role == 'error').toList();
    if (said.isEmpty) return;
    final failed = said.last.role == 'error';
    await Notify.showTask(j.id, failed ? tr('Kaam nahi ho saka', 'The task did not work') : tr('Kaam ho gaya', 'Task done'), said.last.text);
  }
}
