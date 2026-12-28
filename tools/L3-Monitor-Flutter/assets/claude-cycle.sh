#!/usr/bin/env bash
# Runs ONE development cycle with Claude Code, then releases the lock it was given.
# Started by the monitor from the l3pl checkout: claude-cycle.sh OWNER
# Everything is inside main() so a branch switch during the run cannot change this script.
set -uo pipefail
main() {
  # Not "local": finish() still needs these after main() has returned.
  owner="${1:?owner required}"; status=wait
  common="$(cd "$(git rev-parse --git-common-dir)" && pwd)" || exit 1
  lock="$common/codex-loop.lock"
  [[ "$owner" =~ ^[0-9]+-[0-9]+$ ]] || { echo "bad owner"; exit 2; }
  [[ "$(cat "$lock/owner" 2>/dev/null)" == "$owner" ]] || { echo "lock belongs to someone else"; exit 3; }
  # Claiming is atomic, so the same cycle can never be run twice.
  mkdir "$common/l3-claude-$owner" 2>/dev/null || { echo "already claimed"; exit 4; }
  finish() {
    echo "$status $(date +%s)" > "$common/l3-claude-status"
    if [[ "$(cat "$lock/owner" 2>/dev/null)" == "$owner" ]]; then
      date > "$common/l3-finished"
      rm -f "$lock/owner"; rmdir "$lock"
    fi
    rmdir "$common/l3-claude-$owner" 2>/dev/null
  }
  trap finish EXIT
  trap 'exit 130' INT TERM HUP
  echo "running $(date +%s)" > "$common/l3-claude-status"
  # Use the signed-in Claude subscription, never a paid API key.
  unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN
  { cat scripts/cycle.md
    echo "The lock for this cycle is already held for you. Do not run scripts/codex-loop.sh and do not touch files in .git yourself."
    echo "End with the exact line CYCLE_COMPLETE only after a successful merge and verified main CI."
  } | claude -p --permission-mode acceptEdits \
      --allowedTools "Read,Glob,Grep,Edit,Write,Bash(git:*),Bash(gh:*),Bash(flutter:*),Bash(dart:*)" \
      > "$common/l3-claude-result" 2> "$common/l3-claude-errors"
  local code=$?
  if (( code != 0 )); then status=failed
  elif grep -qx 'CYCLE_COMPLETE' <(tr -d '\r' < "$common/l3-claude-result"); then status=ok; fi
}
main "$@"; exit
