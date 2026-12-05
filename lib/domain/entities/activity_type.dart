/// The two activity modes the app records. Running and walking share one
/// mode (`runWalk`) rather than three options, since they sit on the same
/// speed/MET continuum and the rider doesn't need to pre-commit to one.
enum ActivityType {
  cycling,
  runWalk;

  String get label => switch (this) {
        ActivityType.cycling => 'Bicycle Ride',
        ActivityType.runWalk => 'Run / Walk',
      };

  String get storageValue => switch (this) {
        ActivityType.cycling => 'cycling',
        ActivityType.runWalk => 'run_walk',
      };

  /// Filename-safe slug for exported ride files.
  String get fileSlug => switch (this) {
        ActivityType.cycling => 'ride',
        ActivityType.runWalk => 'run_walk',
      };

  static ActivityType fromStorageValue(String? value) {
    return switch (value) {
      'run_walk' => ActivityType.runWalk,
      _ => ActivityType.cycling,
    };
  }
}
