import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Path separator for this OS.
String get sep => Platform.pathSeparator;

/// Windows needs ".exe" names. Linux does not.
String exe(String name) => Platform.isWindows ? '$name.exe' : name;

/// Monitor.cs root: <program folder>\l3pl if it exists, else two folders up.
/// Set the L3_ROOT environment variable to override (needed for a Flutter debug build).
String findRoot() {
  final env = Platform.environment['L3_ROOT'];
  if (env != null && env.isNotEmpty) return env;
  final base = File(Platform.resolvedExecutable).parent.path;
  final inside = '$base${sep}l3pl';
  if (Directory(inside).existsSync()) return inside;
  // Built app in its own folder beside l3pl.
  final beside = '${Directory(base).parent.path}${sep}l3pl';
  if (Directory(beside).existsSync()) return beside;
  final up = Uri.file('$base$sep').resolve('../../').toFilePath();
  return up.replaceFirst(RegExp(r'[\\/]+$'), '');
}

/// Monitor.cs gitPath(): a normal .git folder, or a .git file ("gitdir: <path>") in a worktree.
String gitDirOf(String root) {
  final dot = '$root$sep.git';
  final f = File(dot);
  if (!f.existsSync()) return dot;
  final rel = f.readAsStringSync().trim().substring(7).trim();
  final absolute = rel.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(rel);
  return absolute ? rel : Uri.file('$root$sep').resolve(rel).toFilePath();
}

/// Like Monitor.cs Run(): runs a tool, throws on a non-zero exit code, returns trimmed stdout.
/// Stderr is added only when withStderr is true (Monitor.cs does this for codex only).
Future<String> runTool(String name, List<String> args, String cwd,
    {bool withStderr = false, bool raw = false, Duration timeout = const Duration(seconds: 12)}) async {
  final p = await Process.start(raw ? name : exe(name), args, workingDirectory: cwd);
  final out = p.stdout.transform(utf8.decoder).join();
  final err = p.stderr.transform(utf8.decoder).join();
  final code = await p.exitCode.timeout(timeout, onTimeout: () {
    p.kill();
    throw TimeoutException('$name timed out');
  });
  final o = await out;
  final e = await err;
  if (code != 0) throw Exception(e.isEmpty ? '$name exited with $code' : e);
  return (withStderr ? o + e : o).trim();
}

/// One feature from features.json (Monitor.cs class Entry).
class Entry {
  final String id;
  final String name;
  final String group;
  final String implementation;
  final String testStatus;
  final String notes;
  final bool provisional;
  final List<String> tests;
  final bool hasEvidence;
  final bool streamComplete;
  final String runId;

  Entry({
    required this.id,
    required this.name,
    required this.group,
    required this.implementation,
    required this.testStatus,
    required this.notes,
    required this.provisional,
    required this.tests,
    required this.hasEvidence,
    required this.streamComplete,
    required this.runId,
  });

  factory Entry.fromJson(Map<String, dynamic> j) {
    final ev = j['test_evidence'] as Map<String, dynamic>?;
    final id = (j['id'] ?? '') as String;
    return Entry(
      id: id,
      name: (j['name'] ?? id) as String,
      group: (j['group'] ?? '') as String,
      implementation: (j['implementation'] ?? '') as String,
      testStatus: (j['test_status'] ?? '') as String,
      notes: (j['notes'] ?? '') as String,
      provisional: j['provisional'] == true,
      tests: ((j['tests'] as List?) ?? const []).map((e) => e.toString()).toList(),
      hasEvidence: ev != null,
      streamComplete: ev?['stream_complete'] == true,
      runId: (ev?['run_id'] ?? '') as String,
    );
  }
}

/// One GitHub Actions run (Monitor.cs class BuildInfo).
class BuildInfo {
  final String status, conclusion, headBranch, displayTitle, headSha;
  BuildInfo(this.status, this.conclusion, this.headBranch, this.displayTitle, this.headSha);

  factory BuildInfo.fromJson(Map<String, dynamic> j) => BuildInfo(
        (j['status'] ?? '') as String,
        (j['conclusion'] ?? '') as String,
        (j['headBranch'] ?? '') as String,
        (j['displayTitle'] ?? '') as String,
        (j['headSha'] ?? '') as String,
      );
}

String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String mmss(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Monitor.cs FinishedDate format: "dd MMM yyyy  HH:mm" (two spaces).
String dateStamp(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}  ${hm(d)}';

/// Usage.cs Display format: "ddd HH:mm".
String dayHm(DateTime d) => '${_days[d.weekday - 1]} ${hm(d)}';
