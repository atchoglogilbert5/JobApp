# L3+

Flutter prototype for an international shift marketplace.

## Run locally
Install Flutter, clone this repository, then run:

```sh
flutter create --platforms=android,ios,web --project-name l3pl .
flutter pub get
flutter run
```

The prototype supports local role switching, shift posting, applications, assignment, business contact numbers and clock-in/out. All data is in memory and disappears on restart. Role switching is not authentication. Assignment represents a single demo worker, not a real booking. Do not enter real personal data. No payments, contracts, backend, or live sourcing are implemented. The repository is public. Platform scaffolding must be generated locally. Build and runtime have not been verified.
