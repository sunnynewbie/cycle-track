# Cycle Track

An Android-first ride-tracking application — bicycle rides and running/walking — built with **Flutter**, **Kotlin native platform channels**, **BLoC Clean Architecture**, **SQLite (`sqflite`)**, and an **iOS 27 Liquid Glass** UI (`cupertino_ui` + `liquid_glass_renderer`).

## Screenshots

| Live Ride | Ride History |
| :---: | :---: |
| ![Live Ride](docs/screenshots/live_ride.png) | ![Ride History](docs/screenshots/history.png) |

## Features

- **Native Android GPS & Foreground Service:** Streams location fixes via `MethodChannel` (`com.example.cycle_track/tracking`) and `EventChannel` (`com.example.cycle_track/location_stream`), using Google's Fused Location Provider when Play Services is available (fused GPS/Wi-Fi/cell, faster warm-up, better indoor/urban-canyon behavior) and transparently falling back to raw `LocationManager` (`GPS_PROVIDER` with `NETWORK_PROVIDER` fallback) on devices without it, plus `PARTIAL_WAKE_LOCK` and Android 16+ Live Updates promotion.
- **Bicycle Ride & Run/Walk Activity Types:** An activity picker on the Ride tab switches between cycling and running/walking, each with its own GPS movement-speed filter (so a slow walk still registers while GPS drift at the same speed in cycling mode does not) and its own calorie model — a physics-based cycling power model, or a MET-based model for running/walking — carried through History, ride detail, and exports.
- **Drift-Filtered Ride Metrics:** Filters stationary GPS drift and teleport spikes while tracking live speed, average speed, moving-only average speed, max speed, distance (Haversine), active duration (excluding paused time), and elevation gain/loss.
- **Calorie & Effort Estimate:** Estimates calories burned per activity type and classifies each stretch of the ride as low/moderate/high effort relative to the ride's own average — shown as a dedicated effort-over-time strip on both the live ride and ride detail screens.
- **Route Trace & GPX/TCX Export:** `CustomPainter` route preview (direction-gradient colored, with revisited ground drawn thicker) on live and saved rides, smoothed by a constant-velocity Kalman filter, plus native GPX 1.1 and TCX (Garmin Training Center XML, with lap summary stats) export/sharing via Android `FileProvider`.
- **Local Persistence:** Stores rides (including activity type), GPS track points, and `km`/`mi` unit preferences in SQLite (`sqflite`).
- **History Stats & Streaks:** Weekly/monthly distance and time totals, plus a current/best riding-streak counter, aggregated on the fly from saved rides — no extra schema needed.
- **Liquid Glass UI & Accessibility:** Uses `liquid_glass_renderer` with `LiquidStretch` and `GlassGlow` interactions, TalkBack `Semantics` labels/announcements, `2.0x` dynamic text scaling support, and high-contrast / reduce-motion fallbacks.

## Project Structure

```text
android/app/src/main/kotlin/com/example/cycle_track/
  MainActivity.kt          # MethodChannel, EventChannel, permissions, settings, GPX/TCX share
  RideTrackingService.kt   # Foreground Service, LocationManager, wake lock, Live Updates
  BleHeartRateManager.kt   # BLE heart-rate GATT scan/connect groundwork (not yet wired into the UI)
lib/
  core/utils/              # Haversine/Kalman math, cycling effort/power model, run/walk MET model,
                           # unit formatting, GPX 1.1 + TCX exporters
  domain/                  # Equatable Ride/TrackPoint/ActivityType entities & RideRepository contract
  data/                    # NativeTrackingChannel, RideDatabase (sqflite), RideRepositoryImpl
  presentation/
    bloc/                  # Single-state RideBloc & HistoryBloc
    screens/               # LiveRideScreen, HistoryScreen, RideDetailScreen
    widgets/               # GlassSurface, RouteCanvas, EffortTimeline, LiveActivityPill
test/
  user_journey_test.dart   # End-to-end tests driven through the real screens, from the rider's POV
  fakes/                   # Shared FakeRideRepository test double
docs/
  qa_test_cases.md         # Manual QA test plan and release regression checklist
```

## Setup & Development

1. **Install dependencies:**
   ```sh
   flutter pub get
   ```
2. **Run static analysis & tests:**
   ```sh
   flutter analyze
   flutter test
   ```
3. **Run on an Android device or emulator:**
   ```sh
   flutter run
   ```

> **Note:** `main` is protected against direct pushes. Create a feature branch and open a Pull Request for changes.

## Security Notes

- **Release signing:** `android/app/build.gradle.kts` signs release builds with a real keystore
  when `android/key.properties` is present, and falls back to the debug key (with a build-time
  warning) otherwise. A debug-signed APK must never be distributed outside local testing — anyone
  holding the public debug key can re-sign a modified copy of it. To build a real release:
  1. Generate a keystore: `keytool -genkey -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
  2. Copy `android/key.properties.example` to `android/key.properties` and fill in the real
     values (this file is gitignored — never commit it or the `.jks`).
  3. `flutter build apk --release` / `flutter build appbundle --release` will then sign with it.
- **Data at rest:** Ride history and GPS track points are stored unencrypted in the app's private
  SQLite database. This is an intentional v1 scope decision, not an oversight — the data never
  leaves the device except via an explicit user-initiated GPX/TCX export, and `android:allowBackup`
  is disabled so it can't be extracted via `adb backup`. Revisit if a future release syncs ride
  data off-device.
- **Exported files:** GPX/TCX exports are written to the app's private cache directory and shared
  via a non-exported `FileProvider` (not world-readable). Stale exports are purged on every new
  export (anything older than an hour) rather than accumulating indefinitely.
- **No network access:** The app requests no `INTERNET` permission and makes no network calls; all
  functionality is local to the device.
