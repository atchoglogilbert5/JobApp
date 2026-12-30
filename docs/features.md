# JobApp — Feature tracker

**Current machine-readable tracker:** [features.json](../features.json) (automatically updated from CI). The table below is the historical Run 04 snapshot.

## Run 04 — 2026-12-28

Code and tests: [0365de8](https://github.com/atchoglogilbert5/JobApp/commit/0365de8d2efeeadc1f66bff52db2a413868a3f98). Last completed verified [Flutter CI #11](https://github.com/atchoglogilbert5/JobApp/actions/runs/52307956751) on 598c247: 6/6 passed. Run 04 adds hourly rate inputs, employee gross earnings estimates and two tests; CI for the new commit has not appeared yet. Previous test evidence is provisional until the new commit passes.

20/32 implemented in the prototype; 16/32 verified locally on previous CI, not production. Counts include paused and provisional rows. Firebase hosting and collections are tracked independently as requested.

| Role | Feature / infrastructure | Implemented | Test status | Works |
| --- | --- | --- | --- | --- |
| Platform | International support | Paused | — | — |
| Platform | Flutter foundation | Yes | Passed | Local |
| Platform | Firebase Hosting | No | — | — |
| Platform | Firebase database – companies | No | — | — |
| Platform | Firebase database – employees | No | — | — |
| Platform | Firebase database – shifts | No | — | — |
| Platform | Firebase database – applications | No | — | — |
| All | Firebase Auth — registration | No | — | — |
| All | Firebase Auth — login | No | — | — |
| All | View shifts | Yes | Passed | Local |
| All | Role-specific interfaces | Yes | Passed | Local |
| All | Contact details | Partial | Partial | Partial |
| Employee | Create/edit profile | Yes | Creation passed | Partial |
| Employee | Apply for shifts | Yes | Passed | Local |
| Employee | Accept shifts | Yes | Passed | Local |
| Employee | Decline shifts | Yes | Passed | Local |
| Employee | Clock in | Yes | Passed | Local |
| Employee | Clock out | Yes | Passed | Local |
| Employee | View earnings | Yes | Pending Run 04 | Unverified |
| Employee | Work history | Yes | Passed | Local |
| Employer | Create/edit profile | Yes | Creation passed | Partial |
| Employer | Create shifts | Yes | Passed | Local |
| Employer | Edit shifts | Yes | Passed | Local |
| Employer | Cancel shifts | Yes | Passed | Local |
| Employer | Reject applications | Yes | Passed | Local |
| Employer | Assign employees | Yes | Passed | Local |
| Employer | View assigned employees | Yes | Unverified | Unverified |
| Employer | Verify working hours | Yes | Passed | Local |
| Platform | Notifications — local inbox only | Yes | Passed | Local |
| Platform | Payments | No | — | — |
| Platform | Contracts (provisional) | No | — | — |
| Platform | AI shift sourcing (provisional) | No | — | — |

No production deployment, real authentication, live database persistence, payments, or automated shift sourcing verified. Germany first; international expansion paused. Local earnings are gross estimates only, not payment records. Firebase project configuration and database selection remain outstanding. This file records verified evidence rather than treating every code change as working.

### Improved marketplace UI/UX
Responsive layout, consistent theme, shift search, status filtering and helpful empty states. Further dashboard and filter improvements pending.

UI round 2: role headings, minimum hourly pay, scheduled-only filter and highest-pay sorting.
