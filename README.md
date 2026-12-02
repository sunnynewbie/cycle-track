# Cycle Track

An Android-first bicycle tracking application built with **Flutter**, **Kotlin native platform channels**, **BLoC Clean Architecture**, **SQLite (`sqflite`)**, and an **iOS 27 Liquid Glass** UI (`cupertino_ui` + `liquid_glass_renderer`).

## Screenshots

| Live Ride | Ride History |
| :---: | :---: |
| ![Live Ride](docs/screenshots/live_ride.png) | ![Ride History](docs/screenshots/history.png) |

## Features

- **Native Android GPS & Foreground Service:** Streams location fixes via `MethodChannel` (`com.example.cycle_track/tracking`) and `EventChannel` (`com.example.cycle_track/location_stream`), using Google's Fused Location Provider when Play Services is available (fused GPS/Wi-Fi/cell, faster warm-up, better indoor/urban-canyon behavior) and transparently falling back to raw `LocationManager` (`GPS_PROVIDER` with `NETWORK_PROVIDER` fallback) on devices without it, plus `PARTIAL_WAKE_LOCK` and Android 16+ Live Updates promotion.
- **Drift-Filtered Ride Metrics:** Filters stationary GPS drift and teleport spikes while tracking live speed, average speed, moving-only average speed, max speed, distance (Haversine), active duration (excluding paused time), and elevation gain/loss.
- **Calorie & Effort Estimate:** A physics-based cycling power model (rolling resistance + aerodynamic drag + climbing, using rider weight from Settings) estimates calories burned and classifies each stretch of the ride as low/moderate/high effort relative to the ride's own average — shown as a dedicated effort-over-time strip on both the live ride and ride detail screens.
- **Route Trace & GPX Export:** `CustomPainter` route preview (direction-gradient colored, with revisited ground drawn thicker) on live and saved rides, smoothed by a constant-velocity Kalman filter, plus native GPX 1.1 export/sharing via Android `FileProvider`.
- **Local Persistence:** Stores rides, GPS track points, and `km`/`mi` unit preferences in SQLite (`sqflite`).
- **History Stats & Streaks:** Weekly/monthly distance and time totals, plus a current/best riding-streak counter, aggregated on the fly from saved rides — no extra schema needed.
- **Liquid Glass UI & Accessibility:** Uses `liquid_glass_renderer` with `LiquidStretch` and `GlassGlow` interactions, TalkBack `Semantics` labels/announcements, `2.0x` dynamic text scaling support, and high-contrast / reduce-motion fallbacks.

## Project Structure

```text
android/app/src/main/kotlin/com/example/cycle_track/
  MainActivity.kt          # MethodChannel, EventChannel, permissions, settings, GPX share
  RideTrackingService.kt   # Foreground Service, LocationManager, wake lock, Live Updates
lib/
  core/utils/              # Haversine/Kalman math, effort/power model, unit formatting, GPX 1.1 exporter
  domain/                  # Equatable Ride/TrackPoint entities & RideRepository contract
  data/                    # NativeTrackingChannel, RideDatabase (sqflite), RideRepositoryImpl
  presentation/
    bloc/                  # Single-state RideBloc & HistoryBloc
    screens/               # LiveRideScreen, HistoryScreen, RideDetailScreen
    widgets/               # GlassSurface, RouteCanvas, EffortTimeline, LiveActivityPill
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
