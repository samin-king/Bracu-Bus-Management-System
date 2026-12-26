import { validDate, Member2Error } from './bookingRules.js';
import { TRANSPORT_LOCK, id } from './transportValidation.js';
const hhmm = value => value == null ? null : String(value).slice(0,5);
export function createTransportCatalog(pool) {
  async function list(date, { db = pool } = {}) {
    validDate(date);
    const rows=(await db.query(`SELECT s.*, p.direction, p.sequence_verified, v.id variant_id, v.code variant_code, v.name variant_name,
      r.id route_id,r.code route_code,r.name route_name,b.name bus_name,b.capacity,b.standing_capacity,b.gps_device_id,d.name driver_name
      FROM transport_schedules s JOIN transport_patterns p ON p.id=s.pattern_id
      JOIN transport_variants v ON v.id=p.variant_id JOIN transport_routes r ON r.id=v.route_id
      JOIN transport_buses b ON b.id=s.bus_id AND b.active JOIN transport_drivers d ON d.id=s.driver_id AND d.active
      WHERE s.active AND s.verified AND v.verified AND $1::date>=s.effective_from AND (s.effective_to IS NULL OR $1::date<=s.effective_to)
      AND EXTRACT(DOW FROM $1::date)::integer=ANY(s.service_days)
      AND NOT EXISTS(SELECT 1 FROM transport_service_exceptions e WHERE e.travel_date=$1::date)
      ORDER BY r.code,v.code,s.departure_time,s.id`,[date])).rows;
    if (!rows.length) return [];
    const stops=(await db.query(`SELECT ps.*,st.pickup_time,st.arrival_time,st.schedule_id FROM transport_stop_times st
      JOIN transport_pattern_stops ps ON ps.id=st.pattern_stop_id WHERE st.schedule_id=ANY($1::bigint[]) ORDER BY ps.sequence`,[rows.map(r=>r.id)])).rows;
    // Return destinations are choices from this exact variant's known stops,
    // not an invented ordered return timetable. Existing association IDs keep
    // booking snapshots/FKs compatible without a migration or new endpoint.
    const outboundVariants = [...new Set(rows.filter(r => r.direction === 'outbound').map(r => String(r.variant_id)))];
    const routeStops = outboundVariants.length ? (await db.query(`
      SELECT ps.*,p.variant_id,s.latitude,s.longitude,s.coordinate_reference
      FROM transport_pattern_stops ps JOIN transport_patterns p ON p.id=ps.pattern_id
      JOIN transport_stops s ON s.id=ps.stop_id
      WHERE p.variant_id=ANY($1::bigint[]) AND p.direction='inbound'
        AND p.sequence_verified AND ps.pickup_allowed
      ORDER BY ps.sequence,ps.id`, [outboundVariants])).rows : [];
    return rows.map(row => {
      const scheduledStops = stops.filter(s => String(s.schedule_id) === String(row.id)).map(s => ({
        id:String(s.id),stopId:String(s.stop_id),name:s.label,sequence:s.sequence,
        pickupAllowed:s.pickup_allowed,dropoffAllowed:s.dropoff_allowed,
        pickupTime:hhmm(s.pickup_time),arrivalTime:hhmm(s.arrival_time)
      }));
      const trip = {id:`schedule:${row.id}`,scheduleId:String(row.id),patternId:String(row.pattern_id),routeId:String(row.route_id),variantId:String(row.variant_id),variantCode:row.variant_code,
        label:row.label,route:row.variant_name,bus:row.bus_name,busId:String(row.bus_id),driver:row.driver_name,direction:row.direction,
        departureTime:hhmm(row.departure_time),arrivalTime:hhmm(row.arrival_time),bookingPeriod:row.period,
        capacity:row.capacity,standingCapacity:row.standing_capacity,requiresStops:true,
        dropoffSupported:Boolean(row.sequence_verified && (row.direction === 'inbound' || scheduledStops.some(s => s.dropoffAllowed))),
        sourceId:row.source_id,sourceVerified:row.verified,stopSequenceVerified:row.sequence_verified,
        stops:scheduledStops};
      if (row.direction === 'outbound' && !trip.dropoffSupported && scheduledStops.length === 1) {
        const campus = scheduledStops[0];
        if (campus.pickupAllowed && campus.pickupTime) {
          const seen = new Set([campus.stopId]);
          const destinations = routeStops.filter(s => {
            if (String(s.variant_id) !== String(row.variant_id) || seen.has(String(s.stop_id))) return false;
            seen.add(String(s.stop_id)); return true;
          }).map(s => ({
            id:String(s.id),stopId:String(s.stop_id),name:s.label,
            // All destinations are alternatives after campus, not route order.
            sequence:campus.sequence + 1,pickupAllowed:false,dropoffAllowed:true,
            pickupTime:null,arrivalTime:null,sourcePatternId:String(s.pattern_id),
            latitude:s.latitude,longitude:s.longitude,coordinate_reference:s.coordinate_reference
          })).sort((a,b) => a.name.localeCompare(b.name));
          if (destinations.length) {
            trip.stops = [campus, ...destinations];
            trip.dropoffSupported = true;
            trip.returnDestinationsFromRoute = true;
          }
        }
      }
      return trip;
    });
  }
  return {
    list,
    async lockForBooking(db) { await db.query('SELECT pg_advisory_xact_lock_shared($1)',[TRANSPORT_LOCK]); },
    async bookingSelection(trip,input) {
      if (!trip.requiresStops) return {};
      const pickup=trip.stops.find(s=>s.id===id(input.pickupStopId));
      const drop=input.dropoffStopId == null ? null : trip.stops.find(s=>s.id===id(input.dropoffStopId));
      if (!pickup?.pickupAllowed || !pickup.pickupTime || (input.dropoffStopId != null && !drop) ||
        (trip.dropoffSupported && !drop) || (drop && (!trip.dropoffSupported || !drop.dropoffAllowed || drop.sequence<=pickup.sequence))) throw new Member2Error('invalid_stop_selection');
      return {pickup,dropoff:drop};
    }
  };
}
