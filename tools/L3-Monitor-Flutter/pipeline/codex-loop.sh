#!/usr/bin/env bash
# DRAFT pipelined loop. Not live: copy into l3pl/scripts only after review.
# Develop slot: codex-loop.lock (same name the monitor watches). Develop runs continuously.
# Test slot: a separate tester process merges green PRs while develop works on the next feature.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
unset OPENAI_API_KEY CODEX_API_KEY
common="$(git rev-parse --git-common-dir)"
lock="$common/codex-loop.lock"
tlock="$common/codex-test.lock"
self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
PY="${PYTHON:-python3}"

wait_main_ci() {   # $1 = merge commit sha; succeed only when main CI for that commit passed
  local i sha status conclusion
  for i in $(seq 1 120); do
    read -r sha status conclusion < <(gh run list -w flutter.yml -b main -L 1 --json headSha,status,conclusion \
      --jq '.[0] | "\(.headSha) \(.status) \(.conclusion // "none")"')
    if [[ $sha == "$1" ]]; then
      [[ $status == completed && $conclusion == success ]] && return 0
      [[ $status == completed ]] && return 1
    fi
    sleep 30
  done
  return 1
}

check_and_merge() {   # $1 = PR number; merge only when clean, all checks green, head unchanged
  local pr=$1 sha state merge_sha
  sha="$(gh pr view "$pr" --json headRefOid --jq .headRefOid)"
  timeout 2h gh pr checks "$pr" --watch >/dev/null 2>&1 || true
  state="$(gh pr view "$pr" --json mergeStateStatus,statusCheckRollup)"
  printf '%s' "$state" | "$PY" -c '
import json,sys
d=json.load(sys.stdin); c=[x.get("conclusion") for x in d.get("statusCheckRollup",[])]
ok=d.get("mergeStateStatus")=="CLEAN" and c and all(x in ("SUCCESS","SKIPPED","NEUTRAL") for x in c)
sys.exit(0 if ok else 1)' || return 1
  gh pr merge "$pr" --squash --match-head-commit "$sha"
  merge_sha="$(gh pr view "$pr" --json mergeCommit --jq .mergeCommit.oid)"
  wait_main_ci "$merge_sha"
}

tester() {
  mkdir "$tlock" 2>/dev/null || exit 0
  trap 'rmdir "$tlock" 2>/dev/null || true' EXIT
  while :; do
    pending=( "$common"/l3-test-* )
    [[ -e ${pending[0]} ]] || break
    f="${pending[0]}"; pr="${f##*l3-test-}"
    if check_and_merge "$pr"; then
      rm -f "$f"; echo "merged PR #$pr"
    else
      mv "$f" "$common/l3-failed-$pr"; echo "PR #$pr not merged; kept open for repair" >&2
    fi
  done
}

cycle() {
  git status --short
  git fetch origin main
  gh run list -w flutter.yml -b main -L 1 --json databaseId,headSha,status,conclusion
  gh pr list --base main --json number,headRefName,headRefOid,mergeStateStatus
  git show origin/main:features.json | "$PY" -c '
import json,sys
rows=json.load(sys.stdin)["features"]
order=["registration","login","firebase_companies","firebase_employees","firebase_shifts","firebase_applications"]
for r in sorted(rows,key=lambda x:(x["test_status"]!="failed",x["implementation"]=="partial",order.index(x["id"]) if x["id"] in order else 99)):
 if r.get("provisional") or r["implementation"]=="paused": continue
 if r["test_status"]=="failed" or r["implementation"] in ("partial","not_implemented") or (r["implementation"]=="local" and r["test_status"]!="passed"):
  print(r["id"],r["implementation"],r["test_status"],r.get("notes",""))
'
}

# Agent switch: .git/l3-agent holds "codex" (default) or "claude". Set from the monitor.
agent() {
  local a
  a="$(cat "$common/l3-agent" 2>/dev/null || true)"
  case "$a" in claude|codex) echo "$a" ;; *) echo codex ;; esac
}
run_agent() {   # $1 = prompt, $2 = file that receives the agent's last message
  local prompt="$1" out="$2"
  if [[ "$(agent)" == claude ]]; then
    claude -p "$prompt" --permission-mode acceptEdits --allowedTools "Read,Glob,Grep,Edit,Write,Bash(git:*),Bash(gh:*),Bash(flutter:*),Bash(dart:*)" > "$out" 2>>"$common/agent-stderr.log" || true
  else
    codex exec --sandbox workspace-write -c model_reasoning_effort=low "$prompt" -o "$out"
  fi
}

case "${1:-}" in
  --test)   tester; exit ;;
  --finish)
    test "$(cat "$lock/owner")" = "${2:?owner required}"
    rm "$lock/owner"; rmdir "$lock"; exit ;;
  --start)
    mkdir "$lock" || { echo "Cycle already active"; exit 1; }
    owner="$(date +%s)-$$"; echo "$owner" > "$lock/owner"
    cycle; echo "OWNER $owner"; exit ;;
  --once|"") ;;
  *) exit 2 ;;
esac

mkdir "$lock" || { echo "Cycle already active"; exit 1; }
trap 'rm -f "$lock/owner"; rmdir "$lock"' EXIT
owner="$(date +%s)-$$"
echo "$owner" > "$lock/owner"
if [[ "$(agent)" == claude ]]; then claude --version >/dev/null; else codex login status 2>&1 | grep -qi 'using ChatGPT'; fi
while true; do
  cycle
  result="$common/codex-result"; rm -f "$result"
  run_agent "$(cat scripts/cycle.md) End with CYCLE_PUSHED pr=NUMBER once the PR is open, or CYCLE_COMPLETE if nothing is eligible." "$result"
  if pr="$(sed -n 's/^CYCLE_PUSHED pr=\([0-9]\+\)$/\1/p' "$result" 2>/dev/null | tail -1)" && [[ -n $pr ]]; then
    : > "$common/l3-test-$pr"
    [[ -d $tlock ]] || nohup "$self" --test >>"$common/l3-tester.log" 2>&1 &
    [[ ${1:-} != --once ]] || break
    continue
  fi
  break
done
