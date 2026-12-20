# Cycle Track

An Android-first ride-tracking application — bicycle rides and running/walking — built with **Flutter**, **Kotlin native platform channels**, **BLoC Clean Architecture**, **SQLite (`sqflite`)**, and a high-contrast road-inspired UI (`cupertino_ui`).

## Screenshots

| Live Ride | Ride History |
| :---: | :---: |
| ![Live Ride](docs/screenshots/live_ride.png) | ![Ride History](docs/screenshots/history.png) |

## Features

- **Native Android GPS & Foreground Service:** Streams location fixes via `MethodChannel` (`com.example.cycle_track/tracking`) and `EventChannel` (`com.example.cycle_track/location_stream`), using Google's Fused Location Provider when Play Services is available (fused GPS/Wi-Fi/cell, faster warm-up, better indoor/urban-canyon behavior) and transparently falling back to raw `LocationManager` (`GPS_PROVIDER` with `NETWORK_PROVIDER` fallback) on devices without it, plus `PARTIAL_WAKE_LOCK` and Android 16+ Live Updates promotion.
- **Bicycle Ride & Run/Walk Activity Types:** An activity picker on the Ride tab switches between cycling and running/walking, each with its own GPS movement-speed filter (so a slow walk still registers while GPS drift at the same speed in cycling mode does not) and its own calorie model — a physics-based cycling power model, or a MET-based model for running/walking — carried through History, ride detail, and exports.
- **Drift-Filtered Ride Metrics:** Filters stationary GPS drift and teleport spikes while tracking live speed, average speed, moving-only average speed, max speed, distance (Haversine), active duration (excluding paused time), and elevation gain/loss.
- **Calorie & Effort Estimate:** Estimates calories burned per activity type and classifies each stretch of the ride as low/moderate/high effort relative to the ride's own average — shown over time during a ride, and afterwards as the color of a hill profile you can drag along to read speed, height and time, marked on the route map.
- **Route Trace & GPX/TCX Export:** `CustomPainter` route preview (direction-gradient colored, with revisited ground drawn thicker) on live and saved rides, smoothed by a constant-velocity Kalman filter, plus native GPX 1.1 and TCX (Garmin Training Center XML, with lap summary stats) export/sharing via Android `FileProvider`.
- **Voice Updates:** Spoken announcements, each with its own switch in Settings (on by default): every completed kilometer/mile with time and average speed, and ride start/pause/resume/finish. Uses the phone's own text-to-speech engine and lowers music while speaking.
- **Local Persistence:** Stores rides (including activity type), GPS track points, and `km`/`mi` unit preferences in SQLite (`sqflite`).
- **History Stats & Streaks:** Weekly/monthly distance and time totals, plus a current/best riding-streak counter, aggregated on the fly from saved rides — no extra schema needed.
- **Road Design & Accessibility:** Your distance drawn as one road: the week winds down to the Start button, History is a stretch of road per ride, and the current kilometer fills with paint as you ride. Asphalt, white and signal yellow in light and dark themes (`AppColors`), Overpass road-sign lettering (SIL Open Font License), ride controls pinned within thumb reach, TalkBack `Semantics` labels/announcements, `2.0x` dynamic text scaling support, and card outlines in high-contrast mode.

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
    widgets/               # AppCard, AppButton, ScreenHeader, RouteCanvas, EffortTimeline, LiveActivityPill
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
