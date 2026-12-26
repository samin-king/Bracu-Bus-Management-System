import {directionBookingDecision} from './bookingDirection.js';
import {Member2Error,windowOpen} from './bookingRules.js';
export function createSavedRouteService({pool,tripCatalog,clock=()=>new Date()}) {
 async function get(studentId) {
  return (await pool.query(`SELECT s.variant_id::text AS "variantId",v.name,v.code FROM student_saved_routes s JOIN transport_variants v ON v.id=s.variant_id WHERE s.student_id=$1`,[studentId])).rows[0] || null;
 }
 return {
  get,
  async save(studentId,input) {
   if(!input || Object.keys(input).some(key=>key!=='variantId') || typeof input.variantId!=='string' || !/^[1-9]\d{0,17}$/.test(input.variantId))throw new Member2Error('invalid_route');
   const result=await pool.query(`INSERT INTO student_saved_routes(student_id,variant_id)
    SELECT $1,id FROM transport_variants WHERE id=$2
    ON CONFLICT(student_id) DO UPDATE SET variant_id=EXCLUDED.variant_id,updated_at=NOW() RETURNING variant_id`,[studentId,input.variantId]);
   if(!result.rows.length)throw new Member2Error('route_not_found',404);
   return get(studentId);
  },
  async remove(studentId){await pool.query('DELETE FROM student_saved_routes WHERE student_id=$1',[studentId]);return {removed:true};},
  async ready(studentId){
   const saved=await get(studentId);if(!saved)return {savedRoute:null,booking:null};
   const now=clock();
   const date=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Dhaka',year:'numeric',month:'2-digit',day:'2-digit'}).format(now);
   const tomorrow=new Date(date+'T00:00:00Z');tomorrow.setUTCDate(tomorrow.getUTCDate()+1);
   for(const travelDate of [date,tomorrow.toISOString().slice(0,10)]) {
    const trips=await tripCatalog.list(travelDate);
    const matches=trips.filter(t=>String(t.variantId)===saved.variantId && windowOpen(t,travelDate,now));
    if(!matches.length)continue;
    const booked=(await pool.query("SELECT trip_id,trip_snapshot FROM bookings WHERE student_id=$1 AND travel_date=$2 AND status='confirmed'",[studentId,travelDate])).rows;
    const trip=matches.find(t=>directionBookingDecision(booked,t,trips).allowed);
    if(trip)return {savedRoute:saved,booking:{tripId:trip.id,scheduleId:trip.scheduleId,variantId:saved.variantId,direction:trip.direction,travelDate}};
   }
   return {savedRoute:saved,booking:null};
  }
 };
}
