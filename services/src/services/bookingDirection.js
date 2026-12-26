// Direction is trusted catalog/snapshot metadata, never a booking-request field.
export function bookingDirection(trip) {
  if (trip?.direction === 'inbound' || trip?.direction === 'outbound') return trip.direction;
  const campus = value => /^(campus|bracu(?: campus)?|brac university(?: campus)?(?: \([^)]*\))?)$/i.test(String(value ?? '').trim().replace(/\s+/g, ' '));
  const origin = campus(trip?.origin), destination = campus(trip?.destination);
  if (origin === destination) return null;
  return destination ? 'inbound' : 'outbound';
}

export function directionBookingDecision(bookings, trip, catalog) {
    if (bookings.length >= 4) return {allowed:false,error:'daily_booking_limit'};
    const direction = bookingDirection(trip);
    if (!direction) return {allowed:false,error:'trip_direction_unavailable'};
    for (const booking of bookings) {
      const existing = bookingDirection(booking.trip_snapshot) ?? bookingDirection(catalog.find(t => t.id === booking.trip_id));
      if (!existing) return {allowed:false,error:'existing_booking_direction_unavailable'};
      if (existing === direction) return {allowed:false,error:direction === 'inbound' ? 'to_campus_daily_limit' : 'from_campus_daily_limit'};
    }
    return {allowed:true,error:null};
}
export async function directionBookingPolicy(db,studentId,date,trip,catalog) {
  const bookings=(await db.query("SELECT id,trip_id,trip_snapshot FROM bookings WHERE student_id=$1 AND travel_date=$2 AND status='confirmed' ORDER BY id",[studentId,date])).rows;
  return directionBookingDecision(bookings,trip,catalog);
}
