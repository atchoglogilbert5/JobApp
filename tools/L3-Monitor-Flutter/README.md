# L3+ Development Monitor, Flutter port (not compiled yet)

Port of the WinForms monitor in `tools/L3-Monitor`. The C# files are unchanged.

## Files
- `lib/core.dart`: paths, process runner, tracker model, date formats.
- `lib/monitor.dart`: logic from Monitor.cs (board, phases, cycle start), Usage.cs (Codex usage and pace), Priority.cs (drag order and GitHub save), Dates.cs (first verified date).
- `lib/main.dart`: the screen (header, zone tabs, four groups, usage page, buttons).

## Same behaviour
- Four groups: Still to do, Implementing, Testing, Finished. The group rules follow Monitor.cs `Stage()`.
- Pause/Continue writes or deletes `.git/l3-paused`.
- Cycle start runs `scripts/codex-loop.sh --start` and writes the `l3-ready-<owner>` file.
- Usage reads `codex app-server` (rate limits) and keeps `l3-usage-history`.
- Still to do can be dragged to set priority. The order is saved to GitHub with `gh api`.

## Choosing the AI tool
- `.git/l3-agent` holds `codex` (default) or `claude`. The header button switches it.
- The loop (`scripts/codex-loop.sh`, draft in `pipeline-draft/`) reads the same file and runs `codex exec` or `claude -p`.
- With Claude, the monitor does not read usage limits (Codex only). It shows "Claude CLI ready" when `claude --version` works.
- The Claude flags (`--permission-mode acceptEdits`, `--allowedTools`) are not tested yet. Check them with `claude --help` first.

## Windows and Linux
- Tool names: `exe()` adds `.exe` on Windows only.
- Bash: Git Bash on Windows, `bash` on Linux.
- Python: `PYTHON` environment variable, else the Codex Python on Windows, else `python3`.
- Project folder: `L3_ROOT` environment variable, else the Monitor.cs search.

## Known differences and gaps
- Not compiled or run. Needs Flutter SDK, `flutter pub get`, then `flutter run`.
- No dark-mode-aware colours on the list tiles yet, and the three phase tiles are not drawn (the C# version hides them too).
- Dart `List.sort` is not guaranteed stable. Ties in the priority order may differ from C# in rare cases.
- Git worktree `.git` files: path resolution is a best effort.
- Only the Dev zone has content, as in the C# version.

## Run
    flutter pub get
    flutter run -d windows     (or -d linux)
