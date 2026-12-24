import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/booking.dart';
import '../models/transport_location.dart';

Future<TransportLocations> loadTransportLocations() async {
  String raw;
  try {
    raw = await rootBundle.loadString(
      'packages/bracu_student_booking/assets/transport-locations.json',
    );
  } catch (_) {
    raw = await rootBundle.loadString('assets/transport-locations.json');
  }
  return TransportLocations(jsonDecode(raw) as Json);
}
