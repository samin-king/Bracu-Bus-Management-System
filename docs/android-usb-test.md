# Android USB test

Use a trusted PC with one authorized Android 7 or newer phone, USB debugging enabled and the Android SDK platform tools installed. Run the commands from the integrated worktree. The test app has package ID `edu.bracu.bracu_transport.usbtest`, separate from the regular app.

## Install and start

Install the supplied USB APK on the phone. For a first installation from PowerShell, use the following commands with the build path printed by the build script.

```powershell
& "$env:ANDROID_HOME/platform-tools/adb.exe" devices
& "$env:ANDROID_HOME/platform-tools/adb.exe" install "<path-to-usb-test-apk>"
node scripts/android-usb-test.mjs
```

The launcher forwards port 9443 over USB. The APK connects to `https://127.0.0.1:9443` using the public test certificate embedded at build time. No device-wide CA installation is required. The launcher uses an in-memory PGlite database and Express sessions. It never loads the production database URL.

## Sign in

1. Open the USB test app. Enter a fixture email below and tap **Send sign-in link**.
2. When the PC terminal says the link is ready, press Enter in that terminal. It sends a one-use test link directly to the test app over USB. No real mail is sent.
3. Confirm the sign-in link in the app. Sign out before switching accounts.

| Test email | What to check |
| --- | --- |
| female.student@g.bracu.ac.bd | Book a reserved seat, save a scheduled route and check booking history. |
| male.student@g.bracu.ac.bd | Book standing capacity or a general seat. |
| driver.test@g.bracu.ac.bd | Open Passenger List and refresh after a cancellation. |
| authority.test@g.bracu.ac.bd | Review assignments and complaints. |

The fixture uses today's Dhaka date and a 05:00 booking clock to keep morning bookings available. For the direct trip, book before starting the trip. Use **Bus Booking → Select route** to save a route. Tap the saved route to check for an open departure. No automatic reservation is made.

Type `stop` in the terminal to end the test and remove the port forwarding. The fixture data disappears at shutdown. After an interrupted session, remove only this test's forwarding with `adb reverse --remove tcp:9443` if it is still present.

## Rebuild

Keep the matching certificate and private key under the ignored `.local/android-https` directory on the PC. Never copy the private key to the phone or commit it. For a new pair, use a fresh directory and rebuild the APK. The supplied certificate expires on 21 March 2027 at 10:19 UTC.

```powershell
node scripts/android-usb-test.mjs --self-test
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\build-usb-test.ps1
```

The normal entry point remains `lib/main.dart`. A hosted build needs the actual HTTPS API and frontend origins, the registered Google callback, Android App Links and the matching signing certificate. The USB APK is for local testing only.

## Deployment prerequisites for passenger lists

Apply `database/migrations/007_driver_schedule_links.sql` through the normal migration process before rolling out the new endpoint. Direct trips use the current `trips.driver_id` assignment. For official schedules, an administrator must verify the staff identity and populate `driver_schedule_links` with the corresponding `drivers.id` and `transport_drivers.id`. Numeric equality and matching names do not establish identity. Unlinked official schedules remain hidden.
