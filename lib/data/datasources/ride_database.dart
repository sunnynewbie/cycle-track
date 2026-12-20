import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';

/// Local SQLite datasource with WAL mode, composite indexes, and chunked batches.
class RideDatabase {
  RideDatabase._();
  static final RideDatabase instance = RideDatabase._();

  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database {
    if (_db != null) return Future.value(_db);
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    final dbDir = await getDatabasesPath();
    final path = '$dbDir/cycle_track.db';
    final db = await openDatabase(
      path,
      version: 7,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA journal_mode = WAL');
        await db.execute('PRAGMA synchronous = NORMAL');
        await db.execute('PRAGMA temp_store = MEMORY');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE rides (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            started_at_ms INTEGER NOT NULL,
            ended_at_ms INTEGER NOT NULL,
            duration_ms INTEGER NOT NULL,
            distance_meters REAL NOT NULL,
            avg_speed_mps REAL NOT NULL,
            max_speed_mps REAL NOT NULL,
            elevation_gain_meters REAL NOT NULL,
            elevation_loss_meters REAL NOT NULL DEFAULT 0,
            calories_kcal REAL NOT NULL DEFAULT 0,
            moving_duration_ms INTEGER NOT NULL DEFAULT 0,
            avg_heart_rate_bpm INTEGER,
            max_heart_rate_bpm INTEGER,
            activity_type TEXT NOT NULL DEFAULT 'cycling'
          )
        ''');
        await db.execute('''
          CREATE TABLE track_points (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ride_id INTEGER NOT NULL,
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            altitude REAL NOT NULL,
            speed_mps REAL NOT NULL,
            accuracy REAL NOT NULL,
            timestamp_ms INTEGER NOT NULL,
            FOREIGN KEY (ride_id) REFERENCES rides (id) ON DELETE CASCADE
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_rides_started_at ON rides (started_at_ms DESC)',
        );
        await db.execute(
          'CREATE INDEX idx_track_points_ride_time ON track_points (ride_id, timestamp_ms ASC)',
        );
        await db.execute('''
          CREATE TABLE settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS settings (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_rides_started_at ON rides (started_at_ms DESC)',
          );
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_track_points_ride_time ON track_points (ride_id, timestamp_ms ASC)',
          );
          await db.execute('DROP INDEX IF EXISTS idx_track_points_ride_id');
        }
        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE rides ADD COLUMN elevation_loss_meters REAL NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 5) {
          await db.execute(
            'ALTER TABLE rides ADD COLUMN calories_kcal REAL NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE rides ADD COLUMN moving_duration_ms INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 6) {
          await db.execute('ALTER TABLE rides ADD COLUMN avg_heart_rate_bpm INTEGER');
          await db.execute('ALTER TABLE rides ADD COLUMN max_heart_rate_bpm INTEGER');
        }
        if (oldVersion < 7) {
          await db.execute(
            "ALTER TABLE rides ADD COLUMN activity_type TEXT NOT NULL DEFAULT 'cycling'",
          );
        }
      },
    );
    _db = db;
    return db;
  }

  Future<int> insertRide(Ride ride, List<TrackPoint> points) async {
    final db = await database;
    return db.transaction((txn) async {
      final rideId = await txn.insert('rides', {
        'started_at_ms': ride.startedAtMs,
        'ended_at_ms': ride.endedAtMs,
        'duration_ms': ride.durationMs,
        'distance_meters': ride.distanceMeters,
        'avg_speed_mps': ride.avgSpeedMps,
        'max_speed_mps': ride.maxSpeedMps,
        'elevation_gain_meters': ride.elevationGainMeters,
        'elevation_loss_meters': ride.elevationLossMeters,
        'calories_kcal': ride.caloriesKcal,
        'moving_duration_ms': ride.movingDurationMs,
        'avg_heart_rate_bpm': ride.avgHeartRateBpm,
        'max_heart_rate_bpm': ride.maxHeartRateBpm,
        'activity_type': ride.activityType.storageValue,
      });
      if (points.isNotEmpty) {
        const chunkSize = 500;
        for (var i = 0; i < points.length; i += chunkSize) {
          final end =
              (i + chunkSize < points.length) ? i + chunkSize : points.length;
          final batch = txn.batch();
          for (var j = i; j < end; j++) {
            final p = points[j];
            batch.insert('track_points', {
              'ride_id': rideId,
              'lat': p.lat,
              'lon': p.lon,
              'altitude': p.altitude,
              'speed_mps': p.speedMps,
              'accuracy': p.accuracy,
              'timestamp_ms': p.timestampMs,
            });
          }
          await batch.commit(noResult: true);
        }
      }
      return rideId;
    });
  }

  Future<List<Ride>> listRides() async {
    final db = await database;
    final rows = await db.query('rides', orderBy: 'started_at_ms DESC');
    return rows
        .map(
          (map) => Ride(
            id: map['id'] as int?,
            startedAtMs: (map['started_at_ms'] as num).toInt(),
            endedAtMs: (map['ended_at_ms'] as num).toInt(),
            durationMs: (map['duration_ms'] as num).toInt(),
            distanceMeters: (map['distance_meters'] as num).toDouble(),
            avgSpeedMps: (map['avg_speed_mps'] as num).toDouble(),
            maxSpeedMps: (map['max_speed_mps'] as num).toDouble(),
            elevationGainMeters: (map['elevation_gain_meters'] as num).toDouble(),
            elevationLossMeters:
                (map['elevation_loss_meters'] as num?)?.toDouble() ?? 0.0,
            caloriesKcal: (map['calories_kcal'] as num?)?.toDouble() ?? 0.0,
            movingDurationMs: (map['moving_duration_ms'] as num?)?.toInt() ?? 0,
            avgHeartRateBpm: (map['avg_heart_rate_bpm'] as num?)?.toInt(),
            maxHeartRateBpm: (map['max_heart_rate_bpm'] as num?)?.toInt(),
            activityType: ActivityType.fromStorageValue(map['activity_type'] as String?),
          ),
        )
        .toList();
  }

  /// Reads roughly 80 evenly spaced points, so a long ride costs History no
  /// more than a short one.
  Future<RouteOutline> getRouteOutline(int rideId) async {
    final db = await database;
    final range = (await db.rawQuery(
      'SELECT MIN(id) AS first, MAX(id) AS last FROM track_points WHERE ride_id = ?',
      [rideId],
    ))
        .single;
    final first = range['first'] as int?;
    final last = range['last'] as int?;
    if (first == null || last == null) return const [];
    // A ride's points are saved in one batch, so their ids run in sequence.
    final step = math.max(1, (last - first) ~/ 80);
    final rows = await db.rawQuery(
      'SELECT lat, lon FROM track_points '
      'WHERE ride_id = ? AND ((id - ?) % ? = 0 OR id = ?) ORDER BY timestamp_ms ASC',
      [rideId, first, step, last],
    );
    return [
      for (final row in rows)
        (lat: (row['lat'] as num).toDouble(), lon: (row['lon'] as num).toDouble()),
    ];
  }

  Future<List<TrackPoint>> getRidePoints(int rideId) async {
    final db = await database;
    final rows = await db.query(
      'track_points',
      columns: const [
        'lat',
        'lon',
        'altitude',
        'speed_mps',
        'accuracy',
        'timestamp_ms',
      ],
      where: 'ride_id = ?',
      whereArgs: [rideId],
      orderBy: 'timestamp_ms ASC',
    );
    return rows
        .map(
          (map) => TrackPoint(
            lat: (map['lat'] as num).toDouble(),
            lon: (map['lon'] as num).toDouble(),
            altitude: (map['altitude'] as num).toDouble(),
            speedMps: (map['speed_mps'] as num).toDouble(),
            accuracy: (map['accuracy'] as num).toDouble(),
            timestampMs: (map['timestamp_ms'] as num).toInt(),
          ),
        )
        .toList();
  }

  Future<void> deleteRide(int rideId) async {
    final db = await database;
    await db.delete('rides', where: 'id = ?', whereArgs: [rideId]);
  }

  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows = await db.query(
      'settings',
      columns: const ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
