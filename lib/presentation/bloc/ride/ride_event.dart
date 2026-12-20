import 'package:equatable/equatable.dart';

import '../../../domain/entities/activity_type.dart';
import '../../../domain/entities/heart_rate_reading.dart';
import '../../../domain/entities/ride.dart';

sealed class RideEvent extends Equatable {
  const RideEvent();

  @override
  List<Object?> get props => [];
}

final class RideInitialized extends RideEvent {
  const RideInitialized();
}

final class RideStarted extends RideEvent {
  const RideStarted();
}

final class RideActivityTypeChanged extends RideEvent {
  const RideActivityTypeChanged(this.activityType);

  final ActivityType activityType;

  @override
  List<Object?> get props => [activityType];
}

final class RidePaused extends RideEvent {
  const RidePaused();
}

final class RideResumed extends RideEvent {
  const RideResumed();
}

final class RideStopped extends RideEvent {
  const RideStopped();
}

final class RideDiscarded extends RideEvent {
  const RideDiscarded();
}

final class RideUnitsToggled extends RideEvent {
  const RideUnitsToggled();
}

final class RideWeightChanged extends RideEvent {
  const RideWeightChanged(this.weightKg);

  final double weightKg;

  @override
  List<Object?> get props => [weightKg];
}

final class RideAutoPauseToggled extends RideEvent {
  const RideAutoPauseToggled();
}

final class RideAnnounceDistanceToggled extends RideEvent {
  const RideAnnounceDistanceToggled();
}

final class RideAnnounceEventsToggled extends RideEvent {
  const RideAnnounceEventsToggled();
}

final class RideFullScreenToggled extends RideEvent {
  const RideFullScreenToggled();
}

final class RideErrorCleared extends RideEvent {
  const RideErrorCleared();
}

final class RideOpenSettingsRequested extends RideEvent {
  const RideOpenSettingsRequested();
}

final class RideLocationReceived extends RideEvent {
  const RideLocationReceived(this.point);

  final TrackPoint point;

  @override
  List<Object?> get props => [point];
}

final class RideLocationStreamFailed extends RideEvent {
  const RideLocationStreamFailed(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

final class RideTicked extends RideEvent {
  const RideTicked();
}

final class RideHeartRateReceived extends RideEvent {
  const RideHeartRateReceived(this.reading);

  final HeartRateReading reading;

  @override
  List<Object?> get props => [reading];
}

final class RideSensorConnectionChanged extends RideEvent {
  const RideSensorConnectionChanged(this.connected);

  final bool connected;

  @override
  List<Object?> get props => [connected];
}

final class RideSensorConnectRequested extends RideEvent {
  const RideSensorConnectRequested(this.address);

  final String address;

  @override
  List<Object?> get props => [address];
}

final class RideSensorDisconnectRequested extends RideEvent {
  const RideSensorDisconnectRequested();
}
