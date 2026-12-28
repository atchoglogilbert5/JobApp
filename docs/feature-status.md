# Development status workflow

- `features.json`: canonical feature requirements, implementation status and exact Flutter test names. Implementation values: local, partial, implemented, not_implemented, paused. Local means prototype only.
- `stack.json`: technology/infrastructure inventory, updated when implementation changes.
- `test_status` is set by CI: passed only when all mapped tests complete successfully (partial if test_scope is partial), failed on any mapped failure, not_tested if missing, skipped or incomplete. The Run 04 32-row historical snapshot is in docs/features.md; the JSON is authoritative. Never infer feature coverage from an overall green build.
- When implementing a feature, update its implementation state and map exact test names in features.json. Add targeted tests for unverified functionality. Do not manually set a passing test result.
- Flutter CI saves the generated tracker as an artifact for all runs. Main-branch runs also commit the result to main if the tested source revision is still current; the status-only commit skips CI to prevent a loop. Concurrent changes or branch protection may prevent publishing; artifact remains available.
- Existing autonomous workflow continues to select approved ai-ready issues and open PRs; no API key or scheduler settings are changed by this migration.

Manual local refresh:
```sh
flutter test --machine > events.jsonl
python3 scripts/update_feature_status.py events.jsonl --commit "$(git rev-parse HEAD)" --run-id local --run-url local
```
