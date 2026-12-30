# JobApp agent instructions

## Canonical feature backlog
Read `features.json` at the repository root before selecting work. It is the machine-readable feature tracker migrated from the feature-tracking workflow. `docs/features.md` is a historical snapshot, not the current backlog.

Select one unfinished non-paused, non-provisional feature per run. Prioritize prerequisites and failed tests. Do not implement international expansion while paused. Do not implement provisional contracts or AI sourcing without approval. External Firebase configuration, real payments and deployment require explicit configuration/approval; report blockers rather than inventing credentials or simulating production readiness.

Use minimal context and targeted edits. Add feature-specific tests and maintain the feature's test-name mapping in `features.json`. Run `flutter pub get`, `flutter analyze` and `flutter test` before proposing changes. Do not mark tests passed manually: preserve CI-generated evidence and distinguish local prototype functionality from production readiness. Do not overwrite concurrent CI tracker updates. Stop if no eligible work remains. Never expose secrets or real personal data. Use a review branch for changes.
