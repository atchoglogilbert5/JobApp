# Local Auth emulator (development only)

This proposal adds a loopback-only Firebase Authentication REST adapter for email/password registration and login. The marketplace UI remains the existing local demo: it does not yet authenticate users or isolate their shifts. Do not enter real credentials.

Run a local Firebase Authentication emulator using the Firebase CLI:

```sh
firebase emulators:start --only auth --project demo-l3plus
```

The `demo-` project has no live Firebase resources. The adapter targets `127.0.0.1:9099` and uses only a demo API key. Session tokens are kept in memory by the caller and must never be logged or persisted. An emulator token must not be trusted by deployed services.

Run the mock HTTP tests:

```sh
flutter pub get
flutter test test/firebase_auth_emulator_test.dart
```

The mock tests validate requests, parsing and error handling; they are not an end-to-end emulator sign-in test. Next steps: connect development-only UI, test the actual emulator, and design authenticated user/role isolation before connecting a real Firebase project. No production deployment or real payments.

References: [Firebase Auth Emulator](https://firebase.google.com/docs/emulator-suite/connect_auth), [Firebase Auth REST API](https://firebase.google.com/docs/reference/rest/auth).
