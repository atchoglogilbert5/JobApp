# JobApp

Flutter prototype for a shift marketplace, Germany first.

## Run locally

Install Flutter, clone this repository, then:

```sh
flutter pub get
flutter run -d chrome
```

For Android or iOS, generate the relevant platform scaffolding locally.

## Firebase Hosting

```sh
flutter build web
```

The committed `firebase.json` serves the generated `build/web` directory and supports single-page app routes. GitHub CI checks the web build. The [live demo](https://l3pl-marketplace-7c924.web.app) uses local prototype data. Run `node test/verify-hosting.cjs https://l3pl-marketplace-7c924.web.app` to check HTTP serving. Deployment requires separate authorization.

References: [Flutter web builds](https://docs.flutter.dev/deployment/web), [Firebase Hosting configuration](https://firebase.google.com/docs/hosting/full-config).

The prototype supports local role switching, profiles, shift posting, applications, assignment, contacts, clock-in/out, work history, notifications and gross earnings estimates. All data is in memory and disappears on restart. Role switching is not authentication. Assignment represents a single demo worker, not a real booking. Do not enter real personal data. No payments, contracts, backend, or live sourcing are implemented. The repository is public.

See [features.json](features.json) for the machine-readable feature tracker and [stack.json](stack.json) for infrastructure status.
