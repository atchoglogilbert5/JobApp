# L3+ Monitor in Flutter (draft, not built)

Status: written, not compiled, not run. Needs the Flutter SDK and Windows desktop support on the PC.

Included
- Reads l3pl/features.json and shows four groups: Still to do, Implementing, Testing, Finished.
- Shows "N of M finished" and a single Pause / Continue development button (creates or deletes l3pl/.git/l3-paused).
- Shows Developing or Idle from the existing codex-loop.lock folder.
- Refreshes every 20 seconds.

Not included yet
- Usage meters and speed controls.
- Drag-to-reorder priority.
- Finished dates.
- Live stage tiles (Syncing features, Developing, Upload and GitHub tests).
- The "Testing" group is never filled. The mapping in `Feature.group` is a draft and must match Monitor.cs.

To run on Windows (once Flutter is installed):
  flutter create --platforms=windows .   (in this folder, keeps lib/main.dart and pubspec.yaml)
  flutter run -d windows
