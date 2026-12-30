# JobApp Windows monitor

In a normal Windows clone, run `./Build-Monitor.ps1` from this folder to build and verify a local candidate. The verification runs without starting the development worker. The monitor supports both this folder and a sibling JobApp checkout next to the executable.

Normal launch can start a sync. Use one instance per checkout. A signed-in Codex scheduled worker is needed for development. The CLI tools used are Git Bash, Python, gh and Codex. The local worker should use the same checkout and follow scripts/cycle.md. No account data is included.

Still to do, Implementing, Testing and Finished are the visible statuses. A cycle owner can set .git/l3-stage to OWNER|testing|feature_id and .git/l3-next to OWNER|next_feature_id while preparing independent work. The monitor only accepts the current owner. Commits and uploads are intermediate events. GitHub evidence determines completion. The l3-priorities branch stores only the feature order in priority.txt. Never merge that branch into main.
