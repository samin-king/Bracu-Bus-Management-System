import test from 'node:test';
import assert from 'node:assert/strict';
import {PGlite} from '@electric-sql/pglite';
import session from 'express-session';
import request from 'supertest';
import {migrate} from '../../server/src/utils/database.js';
import {createApp} from '../src/app.js';
import {createDatabaseTripCatalog} from '../src/services/tripCatalog.js';

test('all four members share verified sessions, transport trips and complaints',async()=>{
 const engine=new PGlite();
 const client={async query(sql,params){const r=params?await engine.query(sql,params):(await engine.exec(sql)).at(-1);return {rows:r?.rows||[],rowCount:r?.rows?.length||r?.affectedRows||0};},release(){}};
 const pool={query:client.query,connect:async()=>client};
 const config={frontendUrl:'http://localhost:5173',domain:'g.bracu.ac.bd',secret:'integration-test-secret-at-least-32-characters',cookieName:'sid',ttlMs:3600000,secure:false};
 const messages=[];
 try {
  await migrate(client);await migrate(client);
  await client.query("INSERT INTO users(google_subject,name,email,gender,gender_verified) VALUES('integration','Student','student@g.bracu.ac.bd','female',true)");
  await client.query("INSERT INTO users(google_subject,name,email,role) VALUES('authority','Authority','authority@g.bracu.ac.bd','authority')");
  await client.query("INSERT INTO buses(bus_number,capacity) VALUES('INT-01',37)");
  await client.query("INSERT INTO routes(route_name,origin,destination) VALUES('Campus route','City','Campus')");
  await client.query("INSERT INTO trips(bus_id,route_id,travel_date,departure_time) VALUES(1,1,'2030-01-02','14:00')");
  const app=createApp({config,pool,store:new session.MemoryStore(),tripCatalog:createDatabaseTripCatalog(pool),clock:()=>new Date('2030-01-02T05:00:00Z'),sendEmail:async m=>messages.push(m)});
  const student=request.agent(app),authority=request.agent(app);
  const post=(agent,url,body)=>agent.post(url).set('Origin',config.frontendUrl).send(body);
  async function login(agent,email){await post(agent,'/api/auth/email',{email}).expect(202);const token=new URLSearchParams(new URL(messages.at(-1).url).hash.slice(1)).get('email_token');await post(agent,'/api/auth/email/verify',{token}).expect(200);}
  await request(app).get('/api/trips').expect(401);
  await login(student,'student@g.bracu.ac.bd');
  const trips=(await student.get('/api/student/trips?date=2030-01-02').expect(200)).body;
  assert.equal(trips[0].bus,'INT-01');assert.equal(trips[0].bookingOpen,true);
  const booking=(await post(student,'/api/student/bookings',{tripId:trips[0].id,travelDate:'2030-01-02',seatNumber:1}).expect(201)).body;
  const complaint=(await post(student,'/api/student/complaints',{category:'Late bus',subject:'Delay',description:'Bus was delayed',bookingId:booking.id}).expect(201)).body;
  assert.equal((await student.get('/api/complaints').expect(200)).body[0].id,Number(complaint.id));
  await post(student,'/api/feedback',{target:'trip',trip_id:1,rating:4}).expect(201);
  await post(student,'/api/buses',{bus_number:'FORGED',capacity:37}).expect(403);
  await student.patch('/api/notifications/read-all').set('Origin','https://evil.example').expect(403);
  await login(authority,'authority@g.bracu.ac.bd');
  await authority.patch('/api/authority/complaints/'+complaint.id).set('Origin',config.frontendUrl).send({status:'resolved',response:'Reviewed'}).expect(200);
  const detail=(await student.get('/api/student/complaints/'+complaint.id).expect(200)).body;
  assert.equal(detail.status,'Resolved');assert.equal(detail.response,'Reviewed');
  assert.equal((await student.get('/api/notifications/unread-count').expect(200)).body.count,2);
  await student.patch('/api/notifications/read-all').set('Origin',config.frontendUrl).expect(200);
  assert.equal((await student.get('/api/notifications/unread-count').expect(200)).body.count,0);
  await client.query("INSERT INTO drivers(name,license_number) VALUES ('One','D1'),('Two','D2')");
  await client.query("INSERT INTO users(google_subject,name,email,role,driver_id) VALUES ('d1','One','driver@g.bracu.ac.bd','driver',1)");
  await client.query("UPDATE trips SET driver_id=1 WHERE id=1");
  const driver=request.agent(app), path='/api/drivers/me/trips/1/passengers';
  await login(driver,'driver@g.bracu.ac.bd');
  await request(app).get(path).expect(401);
  for(const agent of [student,authority]) assert.ok([401,403].includes((await agent.get(path)).status));
  const manifest=(await driver.get(path).expect(200)).body;
  assert.deepEqual(manifest[0].passengers,[{name:'Student',seat:1,standing:false}]);
  await client.query('UPDATE trips SET driver_id=2 WHERE id=1');
  await driver.get(path).expect(404);
  assert.deepEqual((await driver.get('/api/drivers/me/passengers').expect(200)).body,[]);
  await client.query('UPDATE trips SET driver_id=1 WHERE id=1');
  await post(student,'/api/student/bookings/'+booking.id+'/cancel',{}).expect(200);
  assert.deepEqual((await driver.get(path).expect(200)).body[0].passengers,[]);
  await post(student,'/api/auth/logout',{}).expect(204);
  await student.get('/api/student/bookings').expect(401);
 }finally{await engine.close();}
});
import {readFile} from 'node:fs/promises';
test('migration upgrades existing Member 1/2 records without replacing complaints',async()=>{
 const engine=new PGlite();
 const client={async query(sql,params){const r=params?await engine.query(sql,params):(await engine.exec(sql)).at(-1);return {rows:r?.rows||[],rowCount:r?.rows?.length||r?.affectedRows||0};}};
 try{
  for(const name of ['001_authentication.sql','002_email_login.sql','002_member2.sql'])await engine.exec(await readFile(new URL('../../database/migrations/'+name,import.meta.url),'utf8'));
  await engine.exec("CREATE TABLE schema_migrations(name text PRIMARY KEY,applied_at timestamptz NOT NULL DEFAULT now()); INSERT INTO schema_migrations(name) VALUES('001_authentication.sql'),('002_email_login.sql'),('002_member2.sql'); INSERT INTO users(google_subject,name,email) VALUES('legacy','Legacy Student','legacy@g.bracu.ac.bd'); INSERT INTO complaints(student_id,category,subject,description,trip_id) VALUES(1,'Late bus','Original subject','Original description','legacy-trip');");
  await migrate(client);await migrate(client);
  const {rows}=await client.query('SELECT * FROM complaints');
  assert.equal(rows.length,1);assert.equal(rows[0].description,'Original description');assert.equal(rows[0].trip_id,'legacy-trip');assert.equal(rows[0].user_id,'1');assert.equal(rows[0].status,'pending');
 }finally{await engine.close();}
});

test('upgrades the four-file local ledger without overwriting fleet or transport grants',async()=>{
 const engine=new PGlite();
 const client={async query(sql,params){const r=params?await engine.query(sql,params):(await engine.exec(sql)).at(-1);return {rows:r?.rows||[],rowCount:r?.rows?.length||r?.affectedRows||0};}};
 const local=['001_authentication.sql','001_bus_route_trip.sql','002_driver.sql','transport_account_roles.sql'];
 try {
  await engine.exec('CREATE TABLE schema_migrations(name text PRIMARY KEY,applied_at timestamptz NOT NULL DEFAULT now())');
  for(const name of local){
   await engine.exec(await readFile(new URL('../../database/migrations/'+name,import.meta.url),'utf8'));
   await client.query('INSERT INTO schema_migrations(name) VALUES($1)',[name]);
  }
  await engine.exec("INSERT INTO users(google_subject,name,email) VALUES('integration-fixture','Fixture','upgrade.fixture@g.bracu.ac.bd'); INSERT INTO transport_account_roles(user_id,role) VALUES(1,'authority'); INSERT INTO buses(bus_number,capacity) VALUES('UPGRADE-FIXTURE',37)");
  await migrate(client);await migrate(client);
  assert.deepEqual((await client.query("SELECT bus_number,capacity,standing_capacity FROM buses")).rows,[{bus_number:'UPGRADE-FIXTURE',capacity:37,standing_capacity:0}]);
  assert.deepEqual((await client.query('SELECT role FROM transport_account_roles')).rows,[{role:'authority'}]);
  const migrations=(await client.query('SELECT name FROM schema_migrations')).rows;
  assert.equal(migrations.length,12);
  assert.ok(migrations.some(row=>row.name==='007_driver_schedule_links.sql'));
 } finally {await engine.close();}
});

test('Google preauthorization resolves explicit grants and denies conflicting assignments',async()=>{
 const engine=new PGlite();
 const client={async query(sql,params){const r=params?await engine.query(sql,params):(await engine.exec(sql)).at(-1);return {rows:r?.rows||[],rowCount:r?.rows?.length||r?.affectedRows||0};}};
 const pool={query:client.query,connect:async()=>client};
 const config={frontendUrl:'http://127.0.0.1:8191',domain:'g.bracu.ac.bd',secret:'fixture-only-integration-session-secret',cookieName:'sid',ttlMs:3600000,secure:false};
 let flow;
 const provider={
  authorizationUrl(value){flow=value;return 'https://accounts.google.com/';},
  async verify(){return {sub:'fixture-verified-subject',email:'verified.fixture@g.bracu.ac.bd',name:'Fixture',email_verified:true,hd:config.domain,nonce:flow.nonce};}
 };
 try {
  await migrate(client);
  await engine.exec("INSERT INTO drivers(name,license_number,status) VALUES('Fixture','INTEGRATION-FIXTURE','ACTIVE'); INSERT INTO users(google_subject,name,email) VALUES('fixture-verified-subject','Fixture','verified.fixture@g.bracu.ac.bd'); INSERT INTO transport_account_roles(user_id,role,driver_id) VALUES(1,'driver',1)");
  const app=createApp({config,pool,provider,store:new session.MemoryStore()});
  const agent=request.agent(app);
  await agent.get('/api/auth/google').expect(302);
  await agent.get('/api/auth/google/callback').query({state:flow.state,code:'fixture-only'}).expect(302);
  assert.equal((await agent.get('/api/auth/me').expect(200)).body.role,'driver');
  await agent.get('/api/drivers/me/trips').expect(200);
  await agent.get('/api/student/bookings').expect(403);
  await agent.post('/api/buses').set('Origin',config.frontendUrl).send({bus_number:'FORBIDDEN',capacity:10}).expect(403);
  await engine.exec("UPDATE users SET role='authority' WHERE id=1");
  await agent.get('/api/auth/me').expect(401);
  const conflicting=request.agent(app);
  await conflicting.get('/api/auth/google').expect(302);
  const denied=await conflicting.get('/api/auth/google/callback').query({state:flow.state,code:'fixture-only'}).expect(302);
  assert.match(denied.headers.location,/account_not_authorized/);
  assert.equal((await client.query('SELECT id FROM users')).rows.length,1);
 } finally {await engine.close();}
});
