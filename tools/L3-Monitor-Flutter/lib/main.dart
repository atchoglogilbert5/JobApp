import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core.dart';
import 'monitor.dart';

void main() => runApp(const MonitorApp());

class MonitorApp extends StatefulWidget {
  const MonitorApp({super.key});

  @override
  State<MonitorApp> createState() => _MonitorAppState();
}

class _MonitorAppState extends State<MonitorApp> {
  late bool dark;
  late final Monitor monitor;

  // Monitor.cs: monitor-theme.txt next to the program; dark unless it says "light".
  String get prefPath => '${File(Platform.resolvedExecutable).parent.path}${sep}monitor-theme.txt';

  @override
  void initState() {
    super.initState();
    final f = File(prefPath);
    dark = !f.existsSync() || f.readAsStringSync() != 'light';
    monitor = Monitor(findRoot());
  }

  @override
  void dispose() {
    monitor.dispose();
    super.dispose();
  }

  void toggleTheme() {
    setState(() => dark = !dark);
    File(prefPath).writeAsStringSync(dark ? 'dark' : 'light');
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1941A1);
    return MaterialApp(
      title: 'L3+   |   Development monitor',
      debugShowCheckedModeBanner: false,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.light),
      darkTheme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.dark),
      home: MonitorPage(monitor: monitor, dark: dark, onToggleTheme: toggleTheme),
    );
  }
}

class MonitorPage extends StatelessWidget {
  const MonitorPage({super.key, required this.monitor, required this.dark, required this.onToggleTheme});

  final Monitor monitor;
  final bool dark;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: monitor,
      builder: (context, _) {
        final m = monitor;
        return Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context, m),
                  const SizedBox(height: 8),
                  _zones(context, m),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 230, child: _nav(context, m)),
                        const VerticalDivider(width: 24),
                        Expanded(child: m.chosen == 6 ? _usage(context, m) : _group(context, m)),
                      ],
                    ),
                  ),
                  Text(m.buildText, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  _bottom(m),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, Monitor m) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Text(m.stateText,
              style: t.titleLarge, overflow: TextOverflow.ellipsis, maxLines: 1),
        ),
        Text(m.meter, textAlign: TextAlign.right, style: t.bodySmall),
        const SizedBox(width: 12),
        OutlinedButton(
          onPressed: () => m.setChosen(m.chosen == 6 ? 0 : 6),
          child: Text(m.chosen == 6 ? '←  Features' : 'Usage & speed'),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: () => m.setAgent(m.agent == 'codex' ? 'claude' : 'codex'),
          child: Text('Agent: ${m.agent}'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: m.togglePause,
          child: Text(m.paused ? 'Continue development' : 'Pause development'),
        ),
        const SizedBox(width: 8),
        OutlinedButton(onPressed: onToggleTheme, child: Text(dark ? 'Light mode' : 'Dark mode')),
      ],
    );
  }

  // Monitor.cs zone tabs: only Dev is active, the others are placeholders.
  Widget _zones(BuildContext context, Monitor m) {
    return Row(
      children: [
        for (var i = 0; i < zoneNames.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: i == 0
                  ? FilledButton.tonal(
                      onPressed: () {},
                      child: Text(zoneNames[i]),
                    )
                  : OutlinedButton(onPressed: null, child: Text(zoneNames[i])),
            ),
          ),
      ],
    );
  }

  Widget _nav(BuildContext context, Monitor m) {
    final total = m.counts[m.zone];
    final done = m.finished[m.zone];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$done of $total finished', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: total > 0 ? done / total : 0),
        const SizedBox(height: 16),
        for (var i = 0; i < groupTitles.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: m.chosen == i
                ? FilledButton.tonal(
                    onPressed: () => m.setChosen(i),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('${m.lists[i].length.toString().padLeft(2, '0')}   ${groupTitles[i]}'),
                    ),
                  )
                : TextButton(
                    onPressed: () => m.setChosen(i),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('${m.lists[i].length.toString().padLeft(2, '0')}   ${groupTitles[i]}'),
                    ),
                  ),
          ),
      ],
    );
  }

  Widget _group(BuildContext context, Monitor m) {
    final items = m.lists[m.chosen];
    Widget body;
    if (items.isEmpty) {
      body = Center(child: Text(emptyTexts[m.chosen]));
    } else if (m.chosen == 0) {
      // Still to do can be dragged to set priority (Priority.cs).
      body = ReorderableListView.builder(
        itemCount: items.length,
        onReorder: (oldIndex, newIndex) {
          var target = newIndex;
          if (target > oldIndex) target -= 1;
          m.dropOrder(items[oldIndex], target);
        },
        itemBuilder: (context, i) => _tile(context, m, items[i], i),
      );
    } else {
      body = ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, i) => _tile(context, m, items[i], i),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${groupTitles[m.chosen]}   ·   ${items.length}',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Expanded(child: body),
        const SizedBox(height: 8),
        Text(m.noteText),
      ],
    );
  }

  Widget _tile(BuildContext context, Monitor m, Entry f, int i) {
    final tag = m.tagFor(f, m.chosen);
    final number = m.chosen == 0 ? '${(i + 1).toString().padLeft(2, '0')}    ' : '';
    return ListTile(
      key: ValueKey(f.id),
      dense: true,
      selected: m.selectedId == f.id,
      title: Text('$number${f.name}', overflow: TextOverflow.ellipsis),
      trailing: tag.isEmpty ? null : Text(tag, style: Theme.of(context).textTheme.bodySmall),
      onTap: () => m.select(f.id),
    );
  }

  Widget _usage(BuildContext context, Monitor m) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Codex usage', style: t.titleLarge),
        const SizedBox(height: 16),
        Text(m.quota, style: t.bodyLarge),
        const SizedBox(height: 16),
        Text(m.trend),
        const SizedBox(height: 16),
        Text(m.speed, style: t.titleMedium),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: m.pace > 0 ? () => m.changePace(-1) : null,
                child: const Text('−  Slow down'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: m.pace < 4 ? () => m.changePace(1) : null,
                child: const Text('+  Speed up'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _bottom(Monitor m) {
    return Row(
      children: [
        Expanded(child: OutlinedButton(onPressed: m.refreshNow, child: const Text('Refresh'))),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton(
            onPressed: () => launchUrl(Uri.parse('https://github.com/atchoglogilbert5/l3pl/actions'),
                mode: LaunchMode.externalApplication),
            child: const Text('GitHub builds  ↗'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton(
            onPressed: () => launchUrl(Uri.parse('https://github.com/atchoglogilbert5/l3pl/pulls'),
                mode: LaunchMode.externalApplication),
            child: const Text('Pull requests  ↗'),
          ),
        ),
      ],
    );
  }
}
