import 'package:flutter/foundation.dart';

import '../models/booking.dart';
import '../services/student_api.dart';
import '../services/transport_api.dart';
import '../models/transport.dart';

class BookingState extends ChangeNotifier {
  BookingState(this.api, {TransportApi? transportApi})
    : transportApi =
          transportApi ??
          (api is HttpStudentApi ? HttpTransportApi(api) : null);
  final TransportApi? transportApi;
  RoutePattern? selectedRoute;
  String? pickupStopId, dropoffStopId;
  List<Trip> get visibleTrips => trips
      .where(
        (t) =>
            selectedRoute == null ||
            (t.json['variantId'] == selectedRoute!.variantId &&
                t.direction == selectedRoute!.direction),
      )
      .toList();
  bool get directionBookingAllowed =>
      availability?.json['directionBookingAllowed'] != false;
  String? get directionBookingMessage => directionBookingAllowed
      ? null
      : ApiFailure(
          availability?.json['directionBookingError']?.toString() ??
              'daily_direction_limit',
        ).toString();
  bool get validStops {
    final trip = availability?.trip;
    if (trip == null || !trip.requiresStops) return true;
    final pickup = trip.stops
        .where((s) => s['id'] == pickupStopId && s['pickupAllowed'] == true)
        .firstOrNull;
    final drop = trip.stops
        .where((s) => s['id'] == dropoffStopId && s['dropoffAllowed'] == true)
        .firstOrNull;
    return pickup != null &&
        (!trip.dropoffSupported ||
            (drop != null &&
                (drop['sequence'] as int) > (pickup['sequence'] as int)));
  }

  Future<void> selectRoute(RoutePattern route) async {
    if (busy) return;
    selectedRoute = route;
    availability = null;
    confirmed = null;
    pickupStopId = null;
    dropoffStopId = null;
    clearSelection();
    notifyListeners();
    await load();
  }

  /// Prefill an existing trip only; never submits or opens a booking window.
  Future<void> openSavedRoute(Json booking, RoutePattern route) async {
    if (busy || hasSelection || uncertain) return;
    selectedRoute = route;
    date = booking['travelDate'] as String;
    availability = null;
    confirmed = null;
    pickupStopId = null;
    dropoffStopId = null;
    clearSelection();
    await load();
    final trip = visibleTrips
        .where((t) => t.id == booking['tripId'].toString())
        .firstOrNull;
    if (trip != null && !hasSelection && !busy) await selectTrip(trip);
  }

  void choosePickup(String? value) {
    if (busy ||
        availability?.open != true ||
        !directionBookingAllowed ||
        availability?.trip.stops.any(
              (s) => s['id'] == value && s['pickupAllowed'] == true,
            ) !=
            true)
      return;
    pickupStopId = value;
    if (!validStops) dropoffStopId = null;
    notifyListeners();
  }

  void chooseDropoff(String? value) {
    if (busy || availability?.open != true || !directionBookingAllowed) return;
    final pickup = availability?.trip.stops
        .where((s) => s['id'] == pickupStopId)
        .firstOrNull;
    if (pickup == null ||
        availability?.trip.stops.any(
              (s) =>
                  s['id'] == value &&
                  s['dropoffAllowed'] == true &&
                  (s['sequence'] as int) > (pickup['sequence'] as int),
            ) !=
            true)
      return;
    dropoffStopId = value;
    notifyListeners();
  }

  final StudentApi api;
  bool _disposed = false;
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  String date = dhakaDate();
  List<Trip> trips = [];
  List<Booking> history = [];
  Availability? availability;
  Booking? confirmed;
  int? seat;
  bool standing = false, busy = false, loading = false;
  bool uncertain = false;
  String? error;
  int _generation = 0;
  bool get hasSelection => seat != null || standing;
  bool get canSubmit =>
      hasSelection &&
      validStops &&
      availability?.open == true &&
      directionBookingAllowed &&
      !busy &&
      !uncertain &&
      confirmed == null;

  Future<void> load() async {
    if (busy) return;
    final generation = ++_generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final selectedTrip = availability?.trip.id;
      final errors = <String>[];
      Future<T?> read<T>(Future<T> request) async {
        try {
          return await request;
        } catch (e) {
          errors.add(e.toString());
          return null;
        }
      }

      final results = await Future.wait<Object?>([
        read(api.trips(date)),
        read(api.bookings()),
        if (selectedTrip != null) read(api.seats(selectedTrip, date)),
      ]);
      if (generation != _generation) return;
      if (results[0] != null) trips = results[0] as List<Trip>;
      if (results[1] != null) history = results[1] as List<Booking>;
      error = errors.isEmpty ? null : errors.join('\n');
      if (results.length > 2 && results[2] != null) {
        availability = results[2] as Availability;
        if (standing
            ? availability!.standing <= 0
            : seat != null && !availability!.selectable(seat!))
          clearSelection();
      }
      if (availability != null)
        availability = _withConfirmedSeats(availability!);
      if (confirmed != null && results[1] != null) {
        confirmed = history.where((b) => b.id == confirmed!.id).firstOrNull;
      }
    } catch (e) {
      if (generation == _generation) error = e.toString();
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> changeDate(String value) async {
    if (busy) return;
    date = value;
    pickupStopId = null;
    dropoffStopId = null;
    availability = null;
    clearSelection();
    confirmed = null;
    await load();
  }

  void clearSelection() {
    seat = null;
    standing = false;
  }

  Future<void> selectTrip(Trip trip) async {
    if (busy) return;
    final generation = ++_generation;
    pickupStopId = null;
    dropoffStopId = null;
    clearSelection();
    availability = null;
    confirmed = null;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await api.seats(trip.id, date);
      if (generation == _generation) availability = _withConfirmedSeats(result);
    } catch (e) {
      if (generation == _generation) error = e.toString();
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void selectSeat(int number) {
    if (busy ||
        availability?.open != true ||
        !directionBookingAllowed ||
        availability?.selectable(number) != true)
      return;
    seat = number;
    standing = false;
    notifyListeners();
  }

  void selectStanding() {
    if (busy ||
        availability?.open != true ||
        !directionBookingAllowed ||
        (availability?.standing ?? 0) <= 0)
      return;
    seat = null;
    standing = true;
    notifyListeners();
  }

  Availability _withConfirmedSeats(Availability data) {
    final booked = <int>{};
    for (final booking in history) {
      if (booking.status != 'confirmed' ||
          booking.json['standing'] == true ||
          booking.json['trip_id']?.toString() != data.trip.id ||
          booking.date != date)
        continue;
      final number = int.tryParse(booking.json['seat_number'].toString());
      if (number != null) booked.add(number);
    }
    if (booked.isEmpty) return data;
    return Availability({
      ...data.json,
      'seats': [
        for (final seat in data.seats)
          booked.contains(seat['number'])
              ? {...seat, 'state': 'Booked', 'selectable': false}
              : seat,
      ],
    });
  }

  Future<void> _refreshAvailability() async {
    final current = availability;
    if (current != null)
      availability = _withConfirmedSeats(
        await api.seats(current.trip.id, date),
      );
  }

  Future<Booking?> submit() async {
    if (!canSubmit) return null;
    busy = true;
    error = null;
    notifyListeners();
    Booking? result;
    try {
      // Recheck server availability/window, without implementing local rules.
      await _refreshAvailability();
      if (!availability!.open) throw ApiFailure('booking_window_closed');
      if (!validStops) throw ApiFailure('invalid_stop_selection');
      if (standing
          ? availability!.standing <= 0
          : !availability!.selectable(seat!))
        throw ApiFailure('booking_conflict');
      result = await api.book({
        'tripId': availability!.trip.id,
        'travelDate': date,
        'seatNumber': seat,
        'standing': standing,
        if (availability!.trip.requiresStops) 'pickupStopId': pickupStopId,
        if (availability!.trip.requiresStops) 'dropoffStopId': dropoffStopId,
      });
      confirmed = result;
      history = [result, ...history.where((b) => b.id != result!.id)];
      if (availability != null)
        availability = _withConfirmedSeats(availability!);
      clearSelection();
      notifyListeners();
    } catch (e) {
      error = e.toString();
      // No automatic retry for an uncertain POST outcome.
      if (e is ApiFailure && e.code == 'network') uncertain = true;
    }
    try {
      await _refreshAvailability();
    } catch (e) {
      error = '${error == null ? '' : '${error!}\n'}Refresh failed: $e';
    }
    try {
      final latest = await api.bookings();
      history = [
        if (result != null && !latest.any((b) => b.id == result!.id)) result,
        ...latest,
      ];
    } catch (e) {
      error = '${error == null ? '' : '${error!}\n'}History refresh failed: $e';
    }
    busy = false;
    notifyListeners();
    return result;
  }

  Future<Booking?> details(String id) async {
    try {
      return await api.booking(id);
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<Booking?> cancel(String id) async {
    if (busy) return null;
    busy = true;
    error = null;
    notifyListeners();
    Booking? result;
    try {
      result = await api.cancel(id);
      history = history.map((b) => b.id == id ? result! : b).toList();
      if (confirmed?.id == id) confirmed = result;
      notifyListeners(); // Remove ticket immediately, even if refresh fails.
      await _refreshAvailability();
      history = await api.bookings();
    } catch (e) {
      error = e.toString();
    }
    busy = false;
    notifyListeners();
    return result;
  }
}
