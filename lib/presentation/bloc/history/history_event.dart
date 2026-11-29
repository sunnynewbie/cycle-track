import 'package:equatable/equatable.dart';

sealed class HistoryEvent extends Equatable {
  const HistoryEvent();

  @override
  List<Object?> get props => [];
}

final class HistoryLoaded extends HistoryEvent {
  const HistoryLoaded();
}

final class HistoryRideDeleted extends HistoryEvent {
  const HistoryRideDeleted(this.rideId);

  final int rideId;

  @override
  List<Object?> get props => [rideId];
}
