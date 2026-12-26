# Integrated Android debug preview

The student UI now uses a shared BRACU navy/blue theme, dashboard shortcuts, booking steps, colour-coded seat cards, ticket summaries and a single authenticated student header. Design tokens live in `flutter_student/lib/theme/student_theme.dart`; reusable layout pieces live in `flutter_student/lib/widgets/student_design.dart`, so later visual revisions can be made without changing booking services.

The entry point now provides login, in-memory server-session handling and role-based navigation. Students open the existing `flutter_student` booking module through a path dependency; authority/admin and driver accounts open the existing transport modules. The backend remains the source of account roles, eligibility, capacity and booking windows. The return-destination catalog now supports same-variant From campus destinations through the existing booking API; no database migration is needed.

For a physical Android phone, enter the Mac frontend proxy origin (for example `http://192.168.0.103:5173`) on the login screen. Leave Frontend origin blank when identical; otherwise it must exactly match backend `FRONTEND_URL`. Use the existing local demo email and password, entered at runtime. Neither password nor cookie is embedded in the APK. The emulator uses `10.0.2.2` for the host Mac; configure Frontend origin separately if needed. The Mac server, Vite proxy and local database must be running. Only debug Android builds allow cleartext traffic. Use trusted Wi-Fi for local HTTP.

The session is memory-only and is lost when the process closes. Login checks `/api/auth/me` rather than trusting a role from a form. Logout clears local state even if offline and normal logout revokes the server session when reachable. App resume revalidates the session without remounting active booking selections. Verified email-link login can be tested on an HTTPS server by copying the link/token into the app; automatic app links and Google OAuth handoff are not implemented in this preview.

## Build a debug APK

From the repository root run:

```bash
./scripts/build-debug-apk.sh
# Optional public/local origin default, never a password:
./scripts/build-debug-apk.sh http://192.168.0.103:5173
```

The verified preview requires Android 7.0 (API 24) or later and an ARM64 device. Both Flutter packages pass analysis and 114 tests in total (77 student + 37 host); the APK signature also verifies. Physical-device execution has not been tested.

The script runs analysis and tests for both packages, then builds an ARM64 Android debug APK. The phone server address can still be changed on the login screen after installation. The output is copied to `.local/artifacts/bracu-transport-debug.apk`. This private preview is not a signed production release and does not require USB installation: transfer the APK to your own Android phone and install it there.

Tooling must include Flutter >=3.47 / Dart >=3.13, a compatible Java JDK and Android SDK with accepted licences. The script discovers tools under ignored `.local/android-build/` or through `FLUTTER_SDK`, `ANDROID_HOME` and `JAVA_HOME`. It keeps Gradle/pub caches local to the repository. On another machine install those tools and rerun the script; SDKs, cookies, passwords and build caches are not source files.

Student dashboard now includes native campus/stoppage maps and campus distances, saved-route booking navigation, profile editing, complaints with history/details, feedback/rating with history, and notifications with read controls. All six use the existing authenticated APIs; no backend, database, booking-window or capacity changes are included. See [student feature integration](../docs/flutter-student-features.md) for API mappings and validation.

Saved-route readiness is checked every 30 seconds while the app is in the foreground on the dashboard. Redirects never discard active selections, booking reviews or pushed forms; this preselects the route/trip and never books automatically. Saving a route replaces the existing preferred route through the server's existing one-route constraint.

Map coordinates come from the same catalog as the website, with valid administrator coordinates taking precedence. Unknown places have no invented pin or distance. OpenStreetMap tiles need internet; road directions use the existing public OSRM provider with a separate client that sends no login credentials. Campus distances are labeled straight-line or approximate area references; requested road distances are estimates, not official bus paths. No GPS service is connected, and there is no simulated bus movement or background push notification service.

No fake QR or invented fare contract is added; ticket support remains limited to the existing booking package contracts. The debug APK is compiled and signature-verified; installation and use of the updated six features on a physical Android phone remain separate checks.

---

﻿# BRACU Transport Android frontend

See [Member 3 — Flutter Contribution](../README.md) for the complete feature
list, file inventory, API contracts, authentication integration and verification.

This app reuses ../server. Standalone launch starts signed out; the parent
application must supply a verified TransportSession after login.

```powershell
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
```

Android SDK and a device/emulator are required for flutter run. Debug builds
allow HTTP for local development; release builds require an HTTPS API.

Students may hold one confirmed To campus ticket and one confirmed From campus ticket per travel date, across all routes, variants, buses and departure times. Seat and standing tickets share this limit. The existing cancellation rules remain in effect. Server date-only travel dates are preserved without UTC shifting, and confirmed seats are immediately marked Booked for their exact trip/date.
