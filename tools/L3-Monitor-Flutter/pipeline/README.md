# Pipelined loop (draft, not live)

What changes
- Develop runs continuously. After it pushes a PR it prints CYCLE_PUSHED pr=N, queues N, and starts the next feature at once.
- A separate tester (--test) waits for each queued PR's checks, merges it only if it is CLEAN with all checks green, then waits for main CI on the merge commit.
- A failed PR is renamed l3-failed-N and left open. The next develop round repairs open PRs with failing checks first.
- Develop skips features that already have an open PR.

Not included yet
- The tracker evidence step (scripts/update_feature_status.py) still runs only through main CI, as before.
- Stopping the tester when the user pauses. Pause still works through l3-paused, which the develop loop checks at the start of each run, but the tester keeps finishing queued merges.

Before going live
1. Review both files, then copy them into l3pl/scripts on a branch and open a PR.
2. Run the --once mode against a real PR while Codex has quota.
3. Keep a backup of the old codex-loop.sh and cycle.md.
