# Cycle Track

An Android-first bicycle tracking application built with **Flutter**, **Kotlin native platform channels** (no third-party location/permission packages), **BLoC Clean Architecture**, **SQLite (`sqflite`)**, and an **iOS 27 Liquid Glass** UI (`cupertino_ui` + `liquid_glass_renderer`).

## Screenshots

| Live Ride | Ride History |
| :---: | :---: |
| ![Live Ride](docs/screenshots/live_ride.png) | ![Ride History](docs/screenshots/history.png) |

## Features

- **Native Android GPS & Foreground Service:** Streams location fixes via `MethodChannel` (`com.example.cycle_track/tracking`) and `EventChannel` (`com.example.cycle_track/location_stream`) backed by `LocationManager` (`GPS_PROVIDER` with `NETWORK_PROVIDER` fallback), `PARTIAL_WAKE_LOCK`, and Android 16+ Live Updates promotion.
- **Drift-Filtered Ride Metrics:** Filters stationary GPS drift and teleport spikes while tracking live speed, average speed, max speed, distance (Haversine), active duration (excluding paused time), and elevation gain.
- **Route Trace & GPX Export:** Lightweight `CustomPainter` route preview on live and saved rides, plus native GPX 1.1 export/sharing via Android `FileProvider`.
- **Local Persistence:** Stores rides, GPS track points, and `km`/`mi` unit preferences in SQLite (`sqflite`).
- **Liquid Glass UI & Accessibility:** Uses `liquid_glass_renderer` with `LiquidStretch` and `GlassGlow` interactions, TalkBack `Semantics` labels/announcements, `2.0x` dynamic text scaling support, and high-contrast / reduce-motion fallbacks.

## Project Structure

```text
android/app/src/main/kotlin/com/example/cycle_track/
  MainActivity.kt          # MethodChannel, EventChannel, permissions, settings, GPX share
  RideTrackingService.kt   # Foreground Service, LocationManager, wake lock, Live Updates
lib/
  core/utils/              # Haversine math, unit formatting, GPX 1.1 exporter
  domain/                  # Equatable Ride/TrackPoint entities & RideRepository contract
  data/                    # NativeTrackingChannel, RideDatabase (sqflite), RideRepositoryImpl
  presentation/
    bloc/                  # Single-state RideBloc & HistoryBloc
    screens/               # LiveRideScreen, HistoryScreen, RideDetailScreen
    widgets/               # GlassSurface, RouteCanvas, LiveActivityPill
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
