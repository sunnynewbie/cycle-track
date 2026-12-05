import 'package:equatable/equatable.dart';

/// A single reading from a connected BLE Heart Rate Service (0x180D) sensor.
class HeartRateReading extends Equatable {
  const HeartRateReading({required this.bpm, required this.timestampMs});

  final int bpm;
  final int timestampMs;

  @override
  List<Object?> get props => [bpm, timestampMs];
}

/// A nearby BLE heart-rate sensor found while scanning, shown so the rider
/// can pick which one to pair.
class BleSensorDevice extends Equatable {
  const BleSensorDevice({required this.address, this.name, required this.rssi});

  final String address;
  final String? name;
  final int rssi;

  @override
  List<Object?> get props => [address, name, rssi];
}
