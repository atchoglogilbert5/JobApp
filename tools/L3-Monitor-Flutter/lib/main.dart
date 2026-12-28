import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'core.dart';
import 'monitor.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Git on Windows can check files out with CRLF, which bash cannot run.
  final script = (await rootBundle.loadString('assets/claude-cycle.sh')).replaceAll('\r', '');
  runApp(MonitorApp(claudeScript: script));
}

/// Opens a page in the normal browser (Process.Start in Monitor.cs).
void openLink(String url) {
  if (Platform.isWindows) {
    Process.start('rundll32', ['url.dll,FileProtocolHandler', url]);
  } else {
    Process.start(Platform.isMacOS ? 'open' : 'xdg-open', [url]);
  }
}

/// Same colours as Monitor.cs Theme().
ThemeData monitorTheme(bool dark) {
  final accent = dark ? const Color(0xFF56E6BF) : const Color(0xFF00685A);
  final text = dark ? const Color(0xFFF5F5F5) : const Color(0xFF192A42);
  final muted = dark ? const Color(0xFFA9B9CF) : const Color(0xFF4A5B70);
  final button = dark ? const Color(0xFF253145) : const Color(0xFFE1E9F3);
  final active = dark ? const Color(0xFF194144) : const Color(0xFFD1F2EB);
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: accent,
    onPrimary: dark ? const Color(0xFF042A25) : Colors.white,
    surface: dark ? const Color(0xFF182131) : Colors.white,
    onSurface: text,
    onSurfaceVariant: muted,
    secondaryContainer: active,
    onSecondaryContainer: accent,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(2));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: Platform.isWindows ? 'Segoe UI' : null,
    scaffoldBackgroundColor: dark ? const Color(0xFF0E1421) : const Color(0xFFF2F6FA),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          backgroundColor: button, foregroundColor: text, side: BorderSide.none, shape: shape),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: shape)),
    textButtonTheme:
        TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: muted, shape: shape)),
  );
}

class MonitorApp extends StatefulWidget {
  const MonitorApp({super.key, required this.claudeScript});

  final String claudeScript;

  @override
  State<MonitorApp> createState() => _MonitorAppState();
}

class _MonitorAppState extends State<MonitorApp> {
  late bool dark;
  late final Monitor monitor;
  late final AppLifecycleListener exitGuard;

  // Monitor.cs: monitor-theme.txt next to the program; dark unless it says "light".
  String get prefPath => '${File(Platform.resolvedExecutable).parent.path}${sep}monitor-theme.txt';

  @override
  void initState() {
    super.initState();
    final f = File(prefPath);
    dark = !f.existsSync() || f.readAsStringSync() != 'light';
    monitor = Monitor(findRoot(), claudeScript: widget.claudeScript);
    // Monitor.cs FormClosing: do not close in the middle of a sync.
    exitGuard = AppLifecycleListener(
      onExitRequested: () async => monitor.syncing ? AppExitResponse.cancel : AppExitResponse.exit,
    );
  }

  @override
  void dispose() {
    exitGuard.dispose();
    monitor.dispose();
    super.dispose();
  }

  void toggleTheme() {
    setState(() => dark = !dark);
    File(prefPath).writeAsStringSync(dark ? 'dark' : 'light');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'L3+   |   Development monitor',
      debugShowCheckedModeBanner: false,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      theme: monitorTheme(false),
      darkTheme: monitorTheme(true),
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
                  Text(m.buildText, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 10),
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
                  const SizedBox(height: 10),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(m.stateText, style: t.titleLarge, overflow: TextOverflow.ellipsis, maxLines: 1),
            ),
            Text(m.meter,
                textAlign: TextAlign.right,
                style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: m.togglePause,
              child: Text(m.paused ? 'Continue development' : 'Pause development'),
            ),
            OutlinedButton(
              onPressed: () => m.setAgent(m.agent == 'codex' ? 'claude' : 'codex'),
              child: Text(m.agent == 'claude' ? 'Agent: Claude' : 'Agent: Codex'),
            ),
            OutlinedButton(
              onPressed: () => m.setChosen(m.chosen == 6 ? 0 : 6),
              child: Text(m.chosen == 6 ? '←  Features' : 'Usage & speed'),
            ),
            OutlinedButton(onPressed: onToggleTheme, child: Text(dark ? 'Light mode' : 'Dark mode')),
          ],
        ),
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
        Text(m.agent == 'claude' ? 'Claude usage' : 'Codex usage', style: t.titleLarge),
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
            onPressed: () => openLink('https://github.com/atchoglogilbert5/l3pl/actions'),
            child: const Text('GitHub builds  ↗'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton(
            onPressed: () => openLink('https://github.com/atchoglogilbert5/l3pl/pulls'),
            child: const Text('Pull requests  ↗'),
          ),
        ),
      ],
    );
  }
}
