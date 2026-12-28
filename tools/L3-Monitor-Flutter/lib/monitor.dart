import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'core.dart';

// Monitor.cs: titles and zone names.
const List<String> groupTitles = ['Still to do', 'Implementing', 'Testing', 'Finished'];
const List<String> zoneNames = ['Dev', 'Shifts', 'Companies', 'Workers'];
// Usage.cs: waits between features, in minutes (index = pace).
const List<int> paceWaits = [30, 15, 5, 1, 0];
// Priority.cs: GitHub endpoint for priority.txt on branch l3-priorities.
const String priorityEndpoint = 'repos/atchoglogilbert5/l3pl/contents/priority.txt';
final RegExp sha40 = RegExp(r'^[0-9a-f]{40}$');

const List<String> groupNotes = [
  'Drag to prioritize. The first eligible feature runs next.',
  'Currently being implemented.',
  'GitHub is running checks.',
  'Dates show the first verified pass on main in local time. Live services may still need setup.',
];
const List<String> emptyTexts = [
  'No pending features',
  'No feature in development',
  'No tests running',
  'No verified features yet',
];

class Window {
  final int usedPercent;
  final int? durationMins;
  final int? resetsAt;
  Window(this.usedPercent, this.durationMins, this.resetsAt);

  static Window? from(dynamic j) {
    if (j == null) return null;
    final m = j as Map<String, dynamic>;
    return Window(
      (m['usedPercent'] as num).toInt(),
      (m['windowDurationMins'] as num?)?.toInt(),
      (m['resetsAt'] as num?)?.toInt(),
    );
  }
}

class LimitsResult {
  final Window? primary;
  final Window? secondary;
  LimitsResult(this.primary, this.secondary);
}

/// Port of Monitor.cs (board, state, cycle start), Usage.cs, Priority.cs and Dates.cs.
/// Field and method names follow the C# where possible.
class Monitor extends ChangeNotifier {
  /// [enabled] false means read-only: it never starts work (used by tests).
  Monitor(this.root, {this.enabled = true, this.claudeScript = '', bool autoStart = true})
      : git = gitDirOf(root) {
    agent = _loadAgent();
    dirty = File(gp('l3-order-pending')).existsSync();
    if (dirty) saveAt = DateTime.now();
    pace = _loadPace();
    changePace(0);
    if (autoStart) {
      refresh();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
    }
  }

  final String root;
  final String git;
  Timer? _timer;

  // Which AI tool runs the development loop: "codex" (default) or "claude" (.git/l3-agent).
  String agent = 'codex';

  // Board state
  List<Entry> features = [];
  List<List<Entry>> lists = [[], [], [], []];
  List<int> counts = [0, 0, 0, 0];
  List<int> finished = [0, 0, 0, 0];
  int zone = 0;
  int chosen = 0;
  String previous = '';
  String? selectedId;
  String noteText = groupNotes[0];

  // Phase / state (Phase, Local, Report)
  bool active = false;
  bool paused = false;
  String task = '';
  String workId = '';
  int workStage = -1;
  String parallelId = '';
  BuildInfo? checkedRun;
  int phaseIndex = -1;
  String stateText = 'L3+    /    Checking';

  // Build line (RefreshBoard)
  String codex = 'Checking Codex';
  String latest = 'Checking GitHub';
  String buildText = '';
  bool loading = false;
  DateTime next = DateTime.fromMillisecondsSinceEpoch(0);

  // Cycle start (StartCycle)
  bool syncing = false;
  final bool enabled;
  /// Text of assets/claude-cycle.sh. Copied into .git before use, so branch switches cannot remove it.
  final String claudeScript;
  DateTime retry = DateTime.fromMillisecondsSinceEpoch(0);

  // Priority (Priority.cs)
  bool dirty = false;
  bool sending = false;
  DateTime saveAt = DateTime(9999);

  // Usage (Usage.cs)
  String meter = 'Usage …';
  String quota = 'Reading Codex usage…';
  String trend = 'Checking usage trend…';
  String speed = '';
  int pace = 4;
  DateTime nextUsage = DateTime.fromMillisecondsSinceEpoch(0);
  bool reading = false;

  // Dates (Dates.cs)
  Map<String, DateTime> firstPass = {};
  String historyHead = '';
  bool historyBusy = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String gp(String p) => '$git$sep${p.replaceAll('/', sep)}';

  // ---------- refresh loop (RefreshBoard) ----------
  Future<void> refresh() async {
    try {
      local();
      final current = File('$root${sep}features.json').readAsStringSync() +
          parallelId +
          workId +
          workStage.toString() +
          active.toString();
      if (current != previous) {
        drawBoard();
        previous = current;
      }
    } catch (_) {
      phase(-1, 'Waiting for local tracker');
    }
    unawaited(saveOrder());
    unawaited(updateUsage());
    unawaited(startCycle());
    if (loading || DateTime.now().isBefore(next)) {
      notifyListeners();
      return;
    }
    unawaited(updateDates());
    loading = true;
    try {
      codex = await agentStatus();
      final json = await runTool(
          'gh', ['run', 'list', '-w', 'flutter.yml', '-L', '1', '--json', 'status,conclusion,headBranch,displayTitle,headSha'], root);
      final runs = (jsonDecode(json) as List).cast<Map<String, dynamic>>();
      final run = BuildInfo.fromJson(runs[0]);
      checkedRun = run;
      latest = '${run.status == 'completed' ? run.conclusion : run.status.replaceAll('_', ' ')}   ·   ${run.headBranch}';
    } catch (_) {
      latest = 'GitHub unavailable';
    } finally {
      buildText = '$codex     •     Latest build    $latest     •     ${hm(DateTime.now())}';
      next = DateTime.now().add(Duration(seconds: active ? 20 : 60));
      loading = false;
    }
    notifyListeners();
  }

  void refreshNow() {
    nextUsage = DateTime.fromMillisecondsSinceEpoch(0);
    next = DateTime.fromMillisecondsSinceEpoch(0);
    refresh();
  }

  String _loadAgent() {
    final f = File(gp('l3-agent'));
    if (!f.existsSync()) return 'codex';
    final a = f.readAsStringSync().trim();
    return a == 'claude' ? 'claude' : 'codex';
  }

  void setAgent(String a) {
    agent = a == 'claude' ? 'claude' : 'codex';
    File(gp('l3-agent')).writeAsStringSync(agent);
    nextUsage = DateTime.fromMillisecondsSinceEpoch(0);
    next = nextUsage;
    retry = nextUsage;
    notifyListeners();
  }

  /// Minutes-long pause after a Claude cycle that failed or found nothing to finish,
  /// so a used-up limit or an empty backlog does not restart Claude every second.
  int claudeWait() {
    if (agent != 'claude') return 0;
    final f = File(gp('l3-claude-status'));
    if (!f.existsSync()) return 0;
    final parts = f.readAsStringSync().trim().split(' ');
    final at = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (at == null || (parts[0] != 'failed' && parts[0] != 'wait')) return 0;
    final left = at + 15 * 60 - DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return left < 0 ? 0 : left;
  }

  Future<String> agentStatus() async {
    if (agent == 'claude') {
      try {
        // Through bash, because npm installs claude as a script and not as claude.exe.
        await runTool(bashPath(), ['-c', 'claude --version'], root, raw: true);
        return 'Claude CLI installed';
      } catch (_) {
        return 'Claude CLI not found';
      }
    }
    return codexStatus();
  }

  Future<String> codexStatus() async {
    try {
      final out = await runTool('codex', ['login', 'status'], root, withStderr: true);
      return out.toLowerCase().contains('chatgpt') ? 'Codex signed in' : 'Check Codex sign-in';
    } catch (_) {
      return 'Codex status unavailable';
    }
  }

  // ---------- Local / Report / Phase (Monitor.cs) ----------
  void local() {
    final ownerFile = File(gp('codex-loop.lock/owner'));
    active = ownerFile.existsSync();
    paused = File(gp('l3-paused')).existsSync();
    final head = File(gp('HEAD')).readAsStringSync().trim();
    final branch = head.replaceAll('ref: refs/heads/', '');
    task = branch.replaceAll('ai/local-', '').replaceAll('-', ' ');
    parallelId = '';
    final owner = active ? ownerFile.readAsStringSync().trim() : '';
    if (active && File(gp('l3-next')).existsSync()) {
      final nf = File(gp('l3-next')).readAsStringSync().trim().split('|');
      if (nf.length == 2 && nf[0] == owner) parallelId = nf[1];
    }
    workId = '';
    workStage = -1;
    if (active && File(gp('l3-stage')).existsSync() && report(File(gp('l3-stage')).readAsStringSync(), owner)) {
      return;
    }
    if (branch.startsWith('ai/local-')) {
      workId = branch.substring(9).replaceAll('-', '_');
      final localRef = File(gp('refs/heads/$branch'));
      final originRef = File(gp('refs/remotes/origin/$branch'));
      final mainRef = File(gp('refs/heads/main'));
      final sha = localRef.existsSync() ? localRef.readAsStringSync().trim() : '';
      workStage = 1;
      if (sha.isNotEmpty && originRef.existsSync() && originRef.readAsStringSync().trim() == sha) {
        workStage = 2;
        final c = checkedRun;
        if (c != null && c.headBranch == branch && c.headSha == sha && c.conclusion == 'failure') workStage = 1;
      } else if (sha.isNotEmpty && mainRef.existsSync() && mainRef.readAsStringSync().trim() != sha) {
        workStage = 1;
      }
    }
    if (!active) {
      if (paused) {
        phase(-1, 'Paused');
      } else if (delay() > 0) {
        phase(-1, 'Next feature in ${mmss(delay())}');
      } else if (claudeWait() > 0) {
        phase(-1, 'Claude stopped   /   Trying again in ${mmss(claudeWait())}');
      } else if (syncing) {
        phase(0, 'Syncing features');
      } else if (DateTime.now().isBefore(retry)) {
        phase(-1, 'Sync failed   /   Retrying');
      } else {
        phase(-1, 'Ready to sync');
      }
      return;
    }
    if (File(gp('l3-ready-$owner')).existsSync()) {
      phase(0, 'Synced   /   Waiting for Codex');
      return;
    }
    if (branch == 'main') {
      phase(0, 'Syncing features');
      return;
    }
    if (!branch.startsWith('ai/local-')) {
      phase(-1, 'Checking branch  $branch');
      return;
    }
    final c = checkedRun;
    if (c != null &&
        c.headBranch == 'main' &&
        c.status == 'in_progress' &&
        workStage == 2 &&
        c.displayTitle.toLowerCase().contains(task.toLowerCase())) {
      workStage = 2;
    }
    phase(workStage == 1 ? 1 : 2, '${groupTitles[workStage]}   /   $task');
  }

  bool report(String line, String owner) {
    final fields = line.trim().split('|');
    if (fields.length != 3 || fields[0] != owner || owner.isEmpty) return false;
    const codes = ['fetch', 'develop', 'localtest', 'done', 'push', 'uploaded', 'testing', 'merge', 'verify', 'blocked'];
    const names = [
      'Syncing features',
      'Developing',
      'Developing  /  Local checks',
      'Preparing GitHub upload',
      'Uploading',
      'Starting GitHub checks',
      'Testing on GitHub',
      'Merging',
      'Checking main build',
      'Blocked',
    ];
    const stages = [-1, 1, 1, 1, 1, 1, 2, 2, 2, -1];
    final i = codes.indexOf(fields[1]);
    if (i < 0) return false;
    workId = fields[2];
    workStage = stages[i];
    phase(i == 0 ? 0 : (i < 4 ? 1 : (i == 9 ? -1 : 2)), names[i] + (workId.isEmpty ? '' : '   /   ${workId.replaceAll('_', ' ')}'));
    return true;
  }

  void phase(int index, String detail) {
    phaseIndex = index;
    if (index == 2 && parallelId.isNotEmpty) {
      phaseIndex = 1;
      detail = 'Developing ${parallelId.replaceAll('_', ' ')}   ·   $detail';
    }
    stateText = 'L3+    /    $detail';
  }

  int stage(Entry f) {
    if (f.provisional || f.implementation == 'paused') return 0;
    if (active && parallelId.isNotEmpty && parallelId == f.id) return 1;
    if (active && workId == f.id && workStage > 0) return workStage;
    if (f.testStatus == 'failed') return 0;
    if (f.hasEvidence && f.streamComplete && f.runId.isNotEmpty) {
      if (f.testStatus == 'passed' && f.implementation == 'local') return 3;
    }
    return 0;
  }

  bool inZone(Entry f, int z) {
    if (z == 0) return true;
    if (z == 1) {
      return f.id.contains('shift') ||
          f.id.contains('applicant') ||
          f.id == 'firebase_applications' ||
          f.id == 'clock_in' ||
          f.id == 'clock_out' ||
          f.id == 'verify_hours';
    }
    if (z == 2) return f.group == 'Employer' || f.id == 'firebase_companies' || f.id == 'contracts';
    return f.group == 'Employee' || f.id == 'firebase_employees' || f.id == 'firebase_applications';
  }

  void drawBoard() {
    final data = jsonDecode(File('$root${sep}features.json').readAsStringSync()) as Map<String, dynamic>;
    features = (data['features'] as List).map((e) => Entry.fromJson(e as Map<String, dynamic>)).toList();
    counts = [0, 0, 0, 0];
    finished = [0, 0, 0, 0];
    lists = [[], [], [], []];
    var here = false;
    for (final f in features) {
      final n = stage(f);
      for (var z = 0; z < 4; z++) {
        if (inZone(f, z)) {
          counts[z]++;
          if (n == 3) finished[z]++;
        }
      }
      if (!inZone(f, zone)) continue;
      if (f.id == workId) here = true;
      lists[n].add(f);
    }
    orderRows();
    final shown = chosen == 6
        ? 6
        : (parallelId.isNotEmpty && lists[1].isNotEmpty
            ? 1
            : (active && here && workStage > 0 ? workStage : chosen));
    showGroup(shown);
  }

  void showGroup(int selected) {
    chosen = selected;
    if (selected == 6 || selected > 3) return;
    final sel = selectedId;
    Entry? picked;
    for (final f in lists[selected]) {
      if (f.id == sel) picked = f;
    }
    noteText = picked != null ? details(picked) : groupNotes[selected];
  }

  void setChosen(int c) {
    showGroup(c);
    notifyListeners();
  }

  String details(Entry f) {
    final date = chosen == 3 ? '   ·   First verified ${finishedDate(f)}' : '';
    final tests = f.tests.isNotEmpty ? f.tests.join(' • ') : 'No tests recorded yet.';
    final body = f.notes.isNotEmpty ? f.notes : tests;
    return '${f.name}$date    ·    ${f.testStatus.replaceAll('_', ' ')}\n$body';
  }

  String tagFor(Entry f, int k) {
    if (k == 3) return finishedDate(f);
    if (f.provisional) return 'Provisional';
    if (f.implementation == 'paused') return 'Paused';
    if (f.testStatus == 'failed') return 'Failed';
    if (f.implementation == 'partial') return 'Partial';
    return '';
  }

  void select(String id) {
    selectedId = id;
    final g = chosen > 3 ? 3 : chosen;
    noteText = groupNotes[g];
    for (final f in lists[g]) {
      if (f.id == id) noteText = details(f);
    }
    notifyListeners();
  }

  // ---------- cycle delay and start (Usage.cs Delay, Monitor.cs StartCycle) ----------
  int delay() {
    final f = File(gp('l3-finished'));
    if (!f.existsSync()) return 0;
    final due = f.lastModifiedSync().toUtc().add(Duration(minutes: paceWaits[pace]));
    final secs = due.difference(DateTime.now().toUtc()).inMilliseconds / 1000.0;
    final s = secs.ceil();
    return s < 0 ? 0 : s;
  }

  String pythonPath() {
    final fromEnv = Platform.environment['PYTHON'];
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
    if (Platform.isWindows) {
      final home = Platform.environment['USERPROFILE'] ?? '';
      return '$home/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe';
    }
    return 'python3';
  }

  String bashPath() => Platform.isWindows ? 'C:/Program Files/Git/bin/bash.exe' : 'bash';

  /// L3_FLUTTER_BIN can name the Flutter bin folder when flutter is not on PATH.
  /// So can a flutter-bin.txt file next to the app.
  Map<String, String> cycleEnvironment() {
    final env = Map<String, String>.from(Platform.environment);
    env['PYTHON'] = pythonPath();
    var flutterBin = env['L3_FLUTTER_BIN'];
    final note = File('${File(Platform.resolvedExecutable).parent.path}${sep}flutter-bin.txt');
    if (flutterBin == null && note.existsSync()) flutterBin = note.readAsStringSync().trim();
    if (flutterBin != null && flutterBin.isNotEmpty) {
      final key = env.keys.firstWhere((k) => k.toUpperCase() == 'PATH', orElse: () => 'PATH');
      env[key] = '$flutterBin${Platform.isWindows ? ';' : ':'}${env[key] ?? ''}';
    }
    return env;
  }

  Future<void> startCycle() async {
    if (!enabled ||
        delay() > 0 ||
        claudeWait() > 0 ||
        syncing ||
        DateTime.now().isBefore(retry) ||
        File(gp('l3-paused')).existsSync() ||
        Directory(gp('codex-loop.lock')).existsSync()) {
      return;
    }
    syncing = true;
    phase(0, 'Syncing features');
    notifyListeners();
    try {
      final bash = bashPath();
      final who = agent;
      final env = cycleEnvironment();
      final proc = await Process.start(bash, ['scripts/codex-loop.sh', '--start'],
          workingDirectory: root, environment: env, includeParentEnvironment: false);
      final outF = proc.stdout.transform(utf8.decoder).join();
      final errF = proc.stderr.transform(utf8.decoder).join();
      final code = await proc.exitCode;
      final out = await outF;
      final err = await errF;
      if (code != 0) throw Exception(err);
      final line = out.trim().split('\n').last.trim();
      if (!RegExp(r'^OWNER [0-9]+-[0-9]+$').hasMatch(line)) throw Exception('bad OWNER line');
      final key = line.substring(6);
      if (File(gp('codex-loop.lock/owner')).readAsStringSync().trim() != key) throw Exception('owner mismatch');
      if (who == 'claude') {
        // Claude is started here. No ready file, so the Codex task cannot claim this cycle too.
        final script = File(gp('l3-claude-cycle.sh'));
        try {
          if (claudeScript.isEmpty) throw Exception('claude script missing');
          script.writeAsStringSync(claudeScript);
          await Process.start(bash, [script.path.replaceAll(r'\', '/'), key],
              workingDirectory: root,
              environment: env,
              includeParentEnvironment: false,
              mode: ProcessStartMode.detached);
        } catch (_) {
          // Claude never started, so give back the lock this app has just taken.
          await runTool(bash, ['scripts/codex-loop.sh', '--finish', key], root, raw: true);
          rethrow;
        }
      } else {
        // Codex: the signed-in Codex scheduled task claims this file (as in Monitor.cs).
        final ready = gp('l3-ready-$key');
        File('$ready.tmp').writeAsStringSync(line);
        await File('$ready.tmp').rename(ready);
      }
    } catch (_) {
      retry = DateTime.now().add(const Duration(minutes: 1));
    } finally {
      syncing = false;
      try {
        local();
      } catch (_) {}
      notifyListeners();
    }
  }

  void togglePause() {
    final f = File(gp('l3-paused'));
    if (f.existsSync()) {
      f.deleteSync();
    } else {
      f.writeAsStringSync('Paused by user');
    }
    try {
      local();
    } catch (_) {}
    unawaited(startCycle());
    notifyListeners();
  }

  // ---------- Priority.cs ----------
  List<String> order() {
    final f = File(gp('l3-priority'));
    return f.existsSync() ? f.readAsLinesSync() : <String>[];
  }

  void orderRows() {
    final ord = order();
    const big = 1 << 30;
    int rank(String id) {
      final i = ord.indexOf(id);
      return i < 0 ? big : i;
    }

    // Tie-break on the current position, because Dart's sort is not stable.
    final at = {for (var i = 0; i < lists[0].length; i++) lists[0][i].id: i};
    lists[0].sort((a, b) {
      final c = rank(a.id).compareTo(rank(b.id));
      return c != 0 ? c : at[a.id]!.compareTo(at[b.id]!);
    });
  }

  List<String> moveOrder(Entry f, int to) {
    final result = <String>[];
    for (final row in lists[0]) {
      if (!identical(row, f)) result.add(row.id);
    }
    final at = to < 0 ? 0 : (to > result.length ? result.length : to);
    result.insert(at, f.id);
    for (final id in order()) {
      if (!result.contains(id)) result.add(id);
    }
    return result;
  }

  /// Called when the user drags a feature to index idx (Priority.cs DragDrop).
  void dropOrder(Entry f, int idx) {
    var target = idx;
    if (target < 0) target = lists[0].length - 1;
    if (target == lists[0].indexWhere((r) => identical(r, f))) return;
    final ids = moveOrder(f, target);
    File(gp('l3-priority')).writeAsStringSync('${ids.join('\n')}\n');
    File(gp('l3-order-pending')).writeAsStringSync('pending');
    orderRows();
    noteText = 'Saving priority to GitHub…';
    dirty = true;
    saveAt = DateTime.now().add(const Duration(seconds: 2));
    notifyListeners();
  }

  Future<void> saveOrder() async {
    if (!enabled || sending || !dirty || DateTime.now().isBefore(saveAt)) return;
    sending = true;
    try {
      final shaFile = File(gp('l3-priority-sha'));
      final sha = shaFile.readAsStringSync().trim();
      if (!sha40.hasMatch(sha)) throw Exception('bad sha');
      final text = File(gp('l3-priority')).readAsStringSync();
      final body = base64.encode(utf8.encode(text));
      final updated = await runTool(
          'gh',
          [
            'api',
            priorityEndpoint,
            '-X',
            'PUT',
            '-f',
            'branch=l3-priorities',
            '-f',
            'message=Reorder-features',
            '-f',
            'content=$body',
            '-f',
            'sha=$sha',
            '--jq',
            '.content.sha',
          ],
          root);
      if (!sha40.hasMatch(updated)) throw Exception('bad response');
      shaFile.writeAsStringSync(updated);
      if (text == File(gp('l3-priority')).readAsStringSync()) {
        File(gp('l3-order-pending')).deleteSync();
        dirty = false;
        noteText = 'Priority saved to GitHub. The next eligible feature starts first.';
      }
    } catch (_) {
      noteText = 'Priority saved locally. GitHub sync failed. Check the priority branch.';
      saveAt = DateTime.now().add(const Duration(minutes: 2));
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  // ---------- Usage.cs ----------
  Future<LimitsResult> readLimits() async {
    final env = Map<String, String>.from(Platform.environment)
      ..remove('OPENAI_API_KEY')
      ..remove('CODEX_API_KEY');
    final p = await Process.start(exe('codex'), ['app-server'], environment: env, includeParentEnvironment: false);
    p.stderr.drain<void>();
    final lines = StreamIterator(p.stdout.transform(utf8.decoder).transform(const LineSplitter()));
    final until = DateTime.now().add(const Duration(seconds: 22));
    try {
      p.stdin.writeln('{"method":"initialize","id":1,"params":{"clientInfo":{"name":"l3_monitor","version":"1.0"}}}');
      while (true) {
        final left = until.difference(DateTime.now());
        if (left.isNegative) throw TimeoutException('codex app-server');
        final more = await lines.moveNext().timeout(left);
        if (!more) throw Exception('codex app-server closed');
        final reply = jsonDecode(lines.current) as Map<String, dynamic>;
        if (reply['id'] == 1) {
          p.stdin.writeln('{"method":"initialized"}');
          p.stdin.writeln('{"method":"account/rateLimits/read","id":2}');
        }
        if (reply['id'] == 2) {
          final rl = (reply['result'] as Map<String, dynamic>)['rateLimits'] as Map<String, dynamic>;
          return LimitsResult(Window.from(rl['primary']), Window.from(rl['secondary']));
        }
      }
    } finally {
      try {
        await p.stdin.close();
      } catch (_) {}
      try {
        await p.exitCode.timeout(const Duration(milliseconds: 1500));
      } catch (_) {
        p.kill();
      }
      await lines.cancel();
    }
  }

  String display(Window? w) {
    if (w == null) return 'Unavailable';
    final d = w.durationMins;
    final label = d == 10080 ? 'Weekly' : (d == null ? 'Current' : (d % 60 == 0 ? '${d ~/ 60}h' : '${d}m'));
    var s = '$label   ${w.usedPercent}% used';
    if (w.resetsAt != null) {
      s += '   ·   resets ${dayHm(DateTime.fromMillisecondsSinceEpoch(w.resetsAt! * 1000).toLocal())}';
    }
    return s;
  }

  String compareText(int now, int last, int earlier) {
    final a = now - last;
    final b = last - earlier;
    final word = a < b ? 'Slowing down' : (a > b ? 'Speeding up' : 'Steady');
    return '$word   ·   $a vs $b points';
  }

  String measure(Window? w) {
    if (w == null || w.resetsAt == null) return 'Trend unavailable';
    final resetAt = w.resetsAt!;
    final path = gp('l3-usage-history');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final rows = <String>[];
    var hour = -1, two = -1, previous = -1, recent = 0;
    final f = File(path);
    if (f.existsSync()) {
      for (final line in f.readAsLinesSync()) {
        final parts = line.split(',');
        if (parts.length != 3) continue;
        final t = int.tryParse(parts[0]);
        final reset = int.tryParse(parts[1]);
        final n = int.tryParse(parts[2]);
        if (t == null || reset == null || n == null) continue;
        if ((reset - resetAt).abs() > 60 || now - t > 7500 || t > now) continue;
        if (n < previous) {
          rows.clear();
          hour = -1;
          two = -1;
        }
        previous = n;
        recent = t;
        rows.add(line);
        if ((now - t - 3600).abs() <= 150) hour = n;
        if ((now - t - 7200).abs() <= 150) two = n;
      }
    }
    if (w.usedPercent < previous) {
      rows.clear();
      hour = -1;
      two = -1;
      recent = 0;
    }
    if (now - recent >= 30) rows.add('$now,$resetAt,${w.usedPercent}');
    f.writeAsStringSync(rows.map((r) => '$r\n').join());
    if (hour < 0) return 'Collecting the first hour of data';
    if (two < 0) return 'Last hour: ${w.usedPercent - hour} points · collecting comparison';
    return compareText(w.usedPercent, hour, two);
  }

  Future<void> updateUsage() async {
    if (reading || DateTime.now().isBefore(nextUsage)) return;
    if (agent != 'codex') {
      // Usage reading uses the Codex app-server. Claude has no equivalent in this monitor yet.
      meter = 'Claude';
      quota = 'Usage is read from Codex only.\nSwitch to Codex to see limits.';
      trend = 'Trend unavailable for Claude.';
      nextUsage = DateTime.now().add(const Duration(minutes: 2));
      notifyListeners();
      return;
    }
    reading = true;
    notifyListeners();
    try {
      final data = await readLimits();
      final p = data.primary;
      final s = data.secondary;
      meter = '${p == null ? 'Short window —' : display(p).split('·')[0].trim()}\n'
          '${s == null ? 'Weekly —' : display(s).split('·')[0].trim()}';
      quota = '${display(p)}\n${display(s)}';
      trend = '${measure(p)}\nLast hour vs prior hour   ·   ${hm(DateTime.now())}';
    } catch (_) {
      meter = 'Usage unavailable';
      quota = 'Codex usage unavailable';
      trend = 'No fresh reading. Retrying automatically.';
    } finally {
      reading = false;
      nextUsage = DateTime.now().add(const Duration(minutes: 2));
      notifyListeners();
    }
  }

  int _loadPace() {
    final f = File(gp('l3-pace'));
    if (f.existsSync()) {
      final m = int.tryParse(f.readAsStringSync().trim());
      if (m != null && paceWaits.contains(m)) return paceWaits.indexOf(m);
    }
    return 4;
  }

  void changePace(int change) {
    final next = pace + change;
    pace = next < 0 ? 0 : (next > 4 ? 4 : next);
    if (change != 0) File(gp('l3-pace')).writeAsStringSync('${paceWaits[pace]}');
    speed = pace == 4 ? 'Max speed · no gap' : '${paceWaits[pace]} min between features';
    notifyListeners();
  }

  // ---------- Dates.cs ----------
  Future<Map<String, DateTime>> history() async {
    final map = <String, DateTime>{};
    final commits = await runTool(
        'git', ['log', '--reverse', '--first-parent', '--format=%H%x20%ct', 'origin/main', '--', 'features.json'], root);
    for (final row in commits.split('\n')) {
      final parts = row.trim().split(' ');
      if (parts.length < 2) continue;
      final text = await runTool('git', ['show', '${parts[0]}:features.json'], root);
      final data = jsonDecode(text) as Map<String, dynamic>;
      for (final j in (data['features'] as List)) {
        final f = Entry.fromJson(j as Map<String, dynamic>);
        if (f.implementation == 'local' &&
            f.testStatus == 'passed' &&
            f.hasEvidence &&
            f.streamComplete &&
            f.runId.isNotEmpty &&
            !map.containsKey(f.id)) {
          map[f.id] = DateTime.fromMillisecondsSinceEpoch(int.parse(parts[1]) * 1000).toLocal();
        }
      }
    }
    return map;
  }

  Future<void> updateDates() async {
    if (historyBusy) return;
    historyBusy = true;
    try {
      final head = await runTool('git', ['rev-parse', 'origin/main'], root);
      if (head != historyHead) {
        firstPass = await history();
        historyHead = head;
      }
    } catch (_) {
    } finally {
      historyBusy = false;
      notifyListeners();
    }
  }

  String finishedDate(Entry f) {
    final d = firstPass[f.id];
    if (d != null) return dateStamp(d);
    return historyBusy ? 'Loading…' : 'Date unavailable';
  }
}
