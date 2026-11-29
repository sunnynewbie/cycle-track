import 'package:equatable/equatable.dart';

import '../../../domain/entities/ride.dart';

enum HistoryStatus { initial, loading, ready, failure }

class HistoryState extends Equatable {
  const HistoryState({
    this.status = HistoryStatus.initial,
    this.rides = const [],
    this.errorMessage,
  });

  final HistoryStatus status;
  final List<Ride> rides;
  final String? errorMessage;

  HistoryState copyWith({
    HistoryStatus? status,
    List<Ride>? rides,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HistoryState(
      status: status ?? this.status,
      rides: rides ?? this.rides,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [status, rides, errorMessage];
}
