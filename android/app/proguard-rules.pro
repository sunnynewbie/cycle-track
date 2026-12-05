# Flutter embedding and the Google Play services location client ship their
# own consumer ProGuard rules bundled in their AARs, which Gradle merges in
# automatically — this file only needs project-specific additions.

# Keep this app's native platform-channel bridge classes: Flutter calls into
# them (and RideTrackingService) by name via Intents/reflection-free method
# channels, but keeping the class names avoids any ambiguity if that changes.
-keep class com.example.cycle_track.** { *; }
