import test from 'node:test';
import assert from 'node:assert/strict';
import {PGlite} from '@electric-sql/pglite';
import {readFile} from 'node:fs/promises';
import {createSavedRouteService} from '../src/services/savedRouteService.js';
test('one saved route per student persists, replaces atomically and checks actual booking windows',async()=>{
 const db=new PGlite();
 try{
 await db.exec('CREATE TABLE users(id BIGINT PRIMARY KEY); CREATE TABLE transport_variants(id BIGINT PRIMARY KEY,name text,code text); CREATE TABLE bookings(student_id bigint,travel_date date,trip_id text,status text,trip_snapshot jsonb DEFAULT \'{}\'::jsonb); INSERT INTO users VALUES(1),(2); INSERT INTO transport_variants VALUES(10,\'Mirpur\',\'02-A\'),(20,\'Uttara\',\'01-A\');');
 await db.exec(await readFile(new URL('../../database/migrations/006_student_saved_route.sql',import.meta.url),'utf8'));
 const pool={query:(...args)=>db.query(...args)};let now=new Date('2030-01-01T19:59:59+06:00');
 const catalog={list:async date=>date==='2030-01-02'?[{id:'schedule:5',scheduleId:'5',variantId:'10',direction:'inbound',departureTime:'06:30'}]:[]};
 const service=createSavedRouteService({pool,tripCatalog:catalog,clock:()=>now});
 assert.equal(await service.get(1),null);await service.save(1,{variantId:'10'});await service.save(2,{variantId:'20'});
 assert.equal((await service.ready(1)).booking,null);now=new Date('2030-01-01T20:00:00+06:00');
 assert.deepEqual((await service.ready(1)).booking,{tripId:'schedule:5',scheduleId:'5',variantId:'10',direction:'inbound',travelDate:'2030-01-02'});
 await service.save(1,{variantId:'20'});assert.equal((await service.get(1)).variantId,'20');assert.equal((await db.query('SELECT count(*) FROM student_saved_routes WHERE student_id=1')).rows[0].count,1);
 assert.equal((await service.get(2)).variantId,'20');await assert.rejects(service.save(1,{variantId:'999'}),/route_not_found/);assert.equal((await service.get(1)).variantId,'20');
 await assert.rejects(service.save(1,{variantId:'10',studentId:2}),/invalid_route/);
 await service.save(1,{variantId:'10'});await db.query("INSERT INTO bookings(student_id,travel_date,trip_id,status) VALUES(1,'2030-01-02','schedule:5','confirmed')");assert.equal((await service.ready(1)).booking,null);
 await db.query("UPDATE bookings SET status='cancelled'");assert.ok((await service.ready(1)).booking);
 await db.query("UPDATE bookings SET status='confirmed',trip_id='different-route',trip_snapshot=$1",[JSON.stringify({direction:'inbound'})]);assert.equal((await service.ready(1)).booking,null);
 await db.query("UPDATE bookings SET trip_snapshot=$1",[JSON.stringify({direction:'outbound'})]);assert.ok((await service.ready(1)).booking);
 await db.query("UPDATE bookings SET status='cancelled'");
 now=new Date('2030-01-02T06:30:00+06:00');assert.equal((await service.ready(1)).booking,null);
 await service.remove(1);assert.equal(await service.get(1),null);assert.equal((await service.get(2)).variantId,'20');
 }finally{await db.close();}
});
