#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
unset OPENAI_API_KEY CODEX_API_KEY
lock="$(git rev-parse --git-common-dir)/codex-loop.lock"
case "${1:-}" in
  --finish)
    test "$(cat "$lock/owner")" = "${2:?owner required}"
    date +%s > "$lock/../codex-last"
    rm "$lock/owner"; rmdir "$lock"; exit ;;
  --start|--once|"") ;;
  *) exit 2 ;;
esac
mkdir "$lock" || { echo "Cycle already active"; exit 1; }
trap 'rm -f "$lock/owner"; rmdir "$lock"' EXIT
owner="$(date +%s)-$$"
echo "$owner" > "$lock/owner"
cycle() {
  git status --short
  git fetch origin main
  gh run list -w flutter.yml -b main -L 1 --json databaseId,headSha,status,conclusion
  gh pr list --base main --json number,headRefName,headRefOid,mergeStateStatus
  git show origin/main:features.json | "${PYTHON:-python3}" -c '
import json,sys
rows=json.load(sys.stdin)["features"]
order=["registration","login","firebase_companies","firebase_employees","firebase_shifts","firebase_applications"]
for r in sorted(rows,key=lambda x:(x["test_status"]!="failed",x["implementation"]=="partial",order.index(x["id"]) if x["id"] in order else 99)):
 if r.get("provisional") or r["implementation"]=="paused": continue
 if r["test_status"]=="failed" or r["implementation"] in ("partial","not_implemented") or (r["implementation"]=="local" and r["test_status"]!="passed"):
  print(r["id"],r["implementation"],r["test_status"],r.get("notes",""))
'
}
if [[ ${1:-} == --start ]]; then
  last=$(cat "$lock/../codex-last" 2>/dev/null || echo 0)
  if (( $(date +%s) - last < 300 )); then echo "Cooling down"; exit; fi
  cycle
  echo "OWNER $owner"
  trap - EXIT
  exit
fi
codex login status 2>&1 | grep -qi 'using ChatGPT'
while true; do
  cycle
  codex exec --sandbox workspace-write -c model_reasoning_effort=low "$(cat scripts/cycle.md)"
  [[ ${1:-} != --once ]] || break
  sleep 300
done
