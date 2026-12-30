# JobApp — Technology and infrastructure

| Infrastructure | Technology | Implemented |
| --- | --- | --- |
| Web hosting | Firebase Hosting | Partial — hosting configuration committed; no deployed site |
| Database – companies | Firebase | Not implemented |
| Database – employees | Firebase | Not implemented |
| Database – shifts | Firebase | Not implemented |
| Database – applications | Firebase | Not implemented |
| User authentication | Firebase Auth | Not implemented |

Flutter / Dart is the frontend; GitHub AG5 (JobApp) stores source; Flutter Test and GitHub Actions run CI. Germany is the initial market; international rollout is paused.

Local company and employee profiles, shifts and applications are in-memory demo data, not persistent Firebase records. Role switching is not authentication. Notifications and work history are local only. No live payments. A Firebase project ID and database product selection (recommend Cloud Firestore) are still needed before connecting production infrastructure. Do not put credentials in this public repository.
