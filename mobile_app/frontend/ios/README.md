# vehnWay for iPhone: setup on a Mac

The iPhone app is the same Flutter app as on Android, plus the Swift code in
this folder. **The iOS code was written on Windows and has not been compiled
yet**, so expect to fix or report a few build errors the first time.

## What you need

- A Mac with Xcode 26 (from the Mac App Store) and CocoaPods
- Flutter **3.35.7**. The project's background-task packages are pinned to
  versions from before Flutter 3.38.
- An iPhone with iOS 16.2 or later to test everything. The app itself runs from
  iOS 15, without the widget and the Live Activity. The End trip button on the
  lock screen needs iOS 17.
- An invitation to the Apple Developer account
- `.env.prod` and `.env.test`, sent to you privately. **Never commit them: the
  repository is public.**

> **Xcode 27:** Apple announced that apps built with the SDK after iOS 26 must
> use its newer "scene" start-up. This project doesn't yet, and Flutter 3.35
> doesn't support it. Build with Xcode 26 until the app moves to a newer
> Flutter.

## One-time setup (account owner)

1. **Apple Developer > Identifiers:** register `com.vehnway.app` with the
   *Sign in with Apple* capability, and `com.vehnway.app.widgets`. If Apple says
   an ID is taken, another account owns it; see "Changing the app ID" below.
2. **Firebase console, project `vehnicatelogin`:** add an iOS app with bundle ID
   `com.vehnway.app` and download its `GoogleService-Info.plist`. Don't add that
   file to the project; only copy three values from it into both `.env` files:

   | .env | GoogleService-Info.plist |
   |---|---|
   | `FIREBASE_IOS_API_KEY` | `API_KEY` |
   | `FIREBASE_IOS_APP_ID` | `GOOGLE_APP_ID` |
   | `FIREBASE_IOS_CLIENT_ID` | `CLIENT_ID` |

   If `.env.test` uses another Firebase project, add an iOS app there too.
3. **Firebase > Authentication > Sign-in method:** turn on *Apple*. For deleting
   accounts, also fill in its Apple team ID, key ID and private key.

## Build and run

1. Put `.env.prod` and `.env.test` in `mobile_app/frontend`.
2. In `mobile_app/frontend/ios`, copy `Flutter/Local.xcconfig.example` to
   `Flutter/Local.xcconfig`. Fill in the Apple team ID and the
   `REVERSED_CLIENT_ID` from `GoogleService-Info.plist`.
3. In `mobile_app/frontend`:

   ```sh
   flutter pub get
   flutter analyze
   flutter test
   cd ios && pod install && cd ..
   flutter run --release --dart-define=ENVIRONMENT=test
   ```

   Use `ENVIRONMENT=prod` for the real database. Don't pass `--flavor`; those
   are Android only.

If Xcode reports a signing error, open `ios/Runner.xcworkspace` (not
`.xcodeproj`) and check *Signing & Capabilities* for both **Runner** and
**VehnwayWidgets**.

## Test on a real iPhone

The simulator has no motion sensors, so a real drive is needed.

- [ ] Sign in with email, Google and Apple; delete a test account of each kind
- [ ] Record a drive of 15+ minutes with the **screen locked** most of the time.
      The map should have no gaps, and the speeds should look right
- [ ] Phone flat on a table, screen up, during a trip: `accel_z` in the database
      reads about **+9.8**, as on Android
- [ ] The lock screen and Dynamic Island show time, distance and speed, and
      **End trip** there saves the trip
- [ ] End a trip while offline, then reopen the app online: the trip gets its end
- [ ] A drive with the camera: no shutter sound, and the pictures are upright and
      in the right colours
- [ ] Add the Start drive widget; tap it with the app closed and with it open
- [ ] The 4 pm reminder and the "Your drive is ready" notification arrive
- [ ] Battery use on a one-hour drive

## Different from Android, because of iOS

- **Swiping the app away ends recording.** Android keeps going. The trip gets its
  end time when the app is next opened.
- **"Your drive is ready" can come late.** iOS decides when an app may check in
  the background. Opening the app checks at once.
- **The floating window is a Live Activity,** which iOS ends after 8 hours. The
  trip itself keeps recording.
- **The widget can't be added from inside the app;** the app explains how.
- **Updates open the App Store** instead of installing inside the app.

## TestFlight

```sh
flutter build ipa --release --dart-define=ENVIRONMENT=prod
```

Upload `build/ios/ipa/*.ipa` with Apple's Transporter app. Raise the number after
the `+` in `pubspec.yaml`'s `version` for every upload.

Before App Store review: fill in the privacy details (location, motion, photos,
account data), give the reviewer a test account, and explain that location runs
in the background only during a trip the driver starts. `Info.plist` says the app
uses only standard encryption (HTTPS); change `ITSAppUsesNonExemptEncryption` if
that stops being true.

## Changing the app ID

Replace `com.vehnway.app` in `ios/Runner.xcodeproj/project.pbxproj` and
`lib/services/firebase_env.dart`. The widget's ID must start with the app's.

## Where things are

| File | What it does |
|---|---|
| `Runner/TripSensorRecorder.swift` | Motion and location recording |
| `Runner/TripBridge.swift` | Live Activity and widget taps |
| `Shared/TripActivity.swift` | Live Activity data and the End trip button's action |
| `VehnwayWidgets/` | How the widget and Live Activity look |
| `Runner/AppDelegate.swift` | Start-up and the background check |
