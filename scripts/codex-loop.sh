#!/usr/bin/env bash
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
command -v codex >/dev/null && command -v gh >/dev/null && command -v python3 >/dev/null && command -v flutter >/dev/null || { echo "Install codex, gh, python3 and flutter first"; exit 1; }
unset OPENAI_API_KEY CODEX_API_KEY
codex login status || exit 1
gh auth status || exit 1
lock="$(git rev-parse --absolute-git-dir)/codex-loop.lock"
mkdir "$lock" || { echo "Loop already running (or stale lock)"; exit 1; }
trap 'rmdir "$lock"' EXIT
trap 'exit 130' INT TERM
while true; do
  (
    set -e
    test -z "$(git status --porcelain)" || { echo "Dirty checkout; resolve before continuing"; exit 1; }
    git switch main
    git pull --ff-only origin main
    # Do not generate duplicate work while a previous proposal awaits review.
    pending=$(gh pr list --state open --json headRefName --jq '[.[] | select(.headRefName | startswith("ai/local-"))] | length')
    if [ "$pending" != 0 ]; then echo "Awaiting review"; exit 0; fi
    feature=$(python3 - <<'PY'
import json
rows=json.load(open("features.json"))["features"]
eligible=[r for r in rows if not r.get("provisional") and r["implementation"]!="paused" and (r["implementation"]!="local" or r["test_status"]!="passed") and not r["id"].startswith("firebase_") and r["id"] not in ("registration","login","payments")]
eligible.sort(key=lambda r:r["test_status"]!="failed")
print(eligible[0]["id"] if eligible else "")
PY
)
    if [ -z "$feature" ]; then echo "No eligible work; waiting"; exit 0; fi
    branch="ai/local-$feature-$(date +%s)"
    git switch -c "$branch"
    codex exec --sandbox workspace-write -c model_reasoning_effort=low "Read AGENTS.md and features.json. Work only on feature ID $feature. Fix failing tests if relevant. Add targeted tests. Do not modify automation, credentials, deployment or CI evidence. Do not commit or push. Stop if blocked."
    flutter pub get
    flutter analyze
    flutter test
    git diff --exit-code -- .github scripts/codex-loop.sh AGENTS.md
    test -z "$(git ls-files --others --exclude-standard .github)"
    git add -A
    if git diff --cached --quiet; then git switch main; echo "No changes; stopping for review"; exit 2; fi
    git commit -m "Implement or repair $feature"
    git push -u origin "$branch"
    gh pr create --base main --head "$branch" --title "AI: $feature" --body "Local Flutter analysis and tests passed. Review before merging. CI owns feature test evidence."
    git switch main
  )
  rc=$?
  if [ "$rc" -ne 0 ]; then echo "Loop stopped on error or blocker ($rc). Inspect checkout before restarting."; exit "$rc"; fi
  sleep 300
done
