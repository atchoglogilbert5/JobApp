import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

// Project folder that holds l3pl. Change this if the project moves.
const String projectRoot =
    r'C:\Users\Kossivi GIlbert\Documents\Codex\2026-12-28\l3-continuous-autonomous-development-objective-develop';

const List<String> groups = ['Still to do', 'Implementing', 'Testing', 'Finished'];

void main() => runApp(const MonitorApp());

class MonitorApp extends StatelessWidget {
  const MonitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'L3+ Development Monitor',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1941A1), useMaterial3: true),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF1941A1),
        useMaterial3: true,
      ),
      home: const MonitorPage(),
    );
  }
}

class Feature {
  final String id;
  final String name;
  final String implementation;
  final String testStatus;

  Feature(this.id, this.name, this.implementation, this.testStatus);

  // Draft mapping of tracker fields to the four groups. Check it against Monitor.cs.
  String get group {
    if (implementation == 'local' && testStatus == 'passed') return 'Finished';
    if (implementation == 'partial') return 'Implementing';
    return 'Still to do';
  }
}

class Snapshot {
  final List<Feature> features;
  final bool paused;
  final bool developing;
  final String error;

  Snapshot(this.features, this.paused, this.developing, this.error);
}

class MonitorPage extends StatefulWidget {
  const MonitorPage({super.key});

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> {
  Snapshot? snap;
  Timer? timer;

  String get sep => Platform.pathSeparator;
  String get repoDir => '$projectRoot${sep}l3pl';
  String get gitDir => '$repoDir$sep.git';

  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 20), (_) => refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final text = await File('$repoDir${sep}features.json').readAsString();
      final data = jsonDecode(text) as Map<String, dynamic>;
      final rows = (data['features'] as List).cast<Map<String, dynamic>>();
      final features = rows
          .map((f) => Feature(
                f['id'] as String,
                (f['name'] ?? f['id']) as String,
                (f['implementation'] ?? '') as String,
                (f['test_status'] ?? '') as String,
              ))
          .toList();
      final paused = File('$gitDir${sep}l3-paused').existsSync();
      final developing = Directory('$gitDir${sep}codex-loop.lock').existsSync();
      if (!mounted) return;
      setState(() => snap = Snapshot(features, paused, developing, ''));
    } catch (e) {
      if (!mounted) return;
      setState(() => snap = Snapshot([], false, false, 'Could not read features.json: $e'));
    }
  }

  void togglePause() {
    final file = File('$gitDir${sep}l3-paused');
    if (file.existsSync()) {
      file.deleteSync();
    } else {
      file.writeAsStringSync('Paused by user');
    }
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = snap;
    return Scaffold(
      appBar: AppBar(title: const Text('L3+   |   Development monitor')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.developing ? 'Developing' : 'Idle',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      FilledButton(
                        onPressed: togglePause,
                        child: Text(s.paused ? 'Continue development' : 'Pause development'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (s.error.isNotEmpty)
                    Text(s.error, style: const TextStyle(color: Colors.red)),
                  Text(
                    '${s.features.where((f) => f.group == 'Finished').length} of ${s.features.length} finished',
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final g in groups)
                          ExpansionTile(
                            title: Text('$g  ·  ${s.features.where((f) => f.group == g).length}'),
                            initiallyExpanded: g == 'Still to do',
                            children: [
                              for (final f in s.features.where((f) => f.group == g))
                                ListTile(
                                  dense: true,
                                  title: Text(f.name),
                                  subtitle: Text('${f.implementation} / ${f.testStatus}'),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
