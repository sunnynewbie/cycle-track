import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/repositories/ride_repository.dart';
import 'history_event.dart';
import 'history_state.dart';

class HistoryBloc extends Bloc<HistoryEvent, HistoryState> {
  HistoryBloc({required this._repository})
      : super(const HistoryState()) {
    on<HistoryLoaded>(_onLoaded);
    on<HistoryRideDeleted>(_onRideDeleted);
  }

  final RideRepository _repository;

  Future<void> _onLoaded(HistoryLoaded event, Emitter<HistoryState> emit) async {
    if (state.status == HistoryStatus.initial) {
      emit(state.copyWith(status: HistoryStatus.loading, clearError: true));
    }
    try {
      final rides = await _repository.listRides();
      emit(state.copyWith(status: HistoryStatus.ready, rides: rides, clearError: true));
    } catch (e) {
      emit(state.copyWith(status: HistoryStatus.failure, errorMessage: e.toString()));
    }
  }

  Future<void> _onRideDeleted(
    HistoryRideDeleted event,
    Emitter<HistoryState> emit,
  ) async {
    try {
      await _repository.deleteRide(event.rideId);
      final updated = state.rides.where((r) => r.id != event.rideId).toList();
      emit(state.copyWith(status: HistoryStatus.ready, rides: updated, clearError: true));
    } catch (e) {
      emit(state.copyWith(status: HistoryStatus.failure, errorMessage: e.toString()));
    }
  }
}
