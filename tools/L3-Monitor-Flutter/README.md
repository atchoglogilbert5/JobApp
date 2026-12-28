# L3+ Development Monitor (Flutter)

Flutter port of the WinForms monitor in `tools/L3-Monitor`, for Windows and Linux. The C# version is unchanged.

## Codex or Claude
The **Agent** button chooses who develops the next feature. The choice is saved in `.git/l3-agent`; Codex is the default.
- **Codex:** as in the C# monitor. The app syncs and the signed-in Codex scheduled task picks up the work.
- **Claude:** the app syncs and then starts Claude Code itself (`assets/claude-cycle.sh`), with the same instructions (`scripts/cycle.md`). It uses the signed-in Claude subscription, not an API key. Claude may edit files and run only `git`, `gh`, `flutter` and `dart`.
- If Claude fails or finishes nothing, the app waits 15 minutes. See `.git/l3-claude-errors` and `.git/l3-claude-result`.
- Both share one lock, so they never work at the same time. A cycle that is already running is not interrupted by the button.
- The Codex scheduled task also starts cycles by itself. Pause it in Codex to use Claude only.
- Usage limits and the trend are shown for Codex only.

## Run
Needs Flutter, Git (Git Bash on Windows), `gh`, Python, and `codex` or `claude` signed in.

    flutter create --platforms=windows,linux .
    flutter run -d windows     (or -d linux)

Set `L3_ROOT` to the l3pl checkout, and `L3_FLUTTER_BIN` if Flutter is not on PATH.
Opening the app can start real work, as in the C# monitor. Run only one monitor per checkout.

`pipeline/` is a separate loop draft. The app does not use it.
