// A separate, ephemeral development server. Never load .env or a database URL.
import {PGlite} from '@electric-sql/pglite';
import session from 'express-session';
import {readFile} from 'node:fs/promises';
import {randomBytes} from 'node:crypto';
import https from 'node:https';
import {spawnSync} from 'node:child_process';
import {join} from 'node:path';
import {createInterface} from 'node:readline';
import assert from 'node:assert/strict';
import {migrate} from '../server/src/utils/database.js';
import {createApp} from '../services/src/app.js';
import {seedTransport} from '../services/src/services/transportSeed.js';
import {createBookingTripCatalog} from '../services/src/services/bookingTripCatalog.js';

const read = path => readFile(new URL('../'+path,import.meta.url));
const cert = await read('.local/android-https/cert.pem');
const key = await read('.local/android-https/key.pem');
const check = process.argv.includes('--self-test');
const port = 9443;
const origin = 'https://127.0.0.1:'+port;
const adb = join(process.env.ANDROID_HOME || process.env.ANDROID_SDK_ROOT || '', 'platform-tools','adb.exe');
function device(args,input) {
  const result=spawnSync(adb,args,{input,encoding:'utf8',timeout:10000,windowsHide:true});
  if(result.status!==0 || /Error:/.test(result.stdout || '')) throw Error('Connect one USB debugging device with the testing APK installed.');
}
const engine = new PGlite();
// Serialize transactions on the single embedded PostgreSQL connection.
let tail = Promise.resolve();
async function connect() {
  const previous = tail;
  let release;
  tail = new Promise(done=>{ release=done; });
  await previous;
  return {query:(sql,params)=>engine.query(sql,params),release};
}
const pool={connect,async query(...args){
  const db=await connect();
  try { return await db.query(...args); } finally { db.release(); }
}};
await migrate({query:(sql,params)=>params?engine.query(sql,params):engine.exec(sql)});
await seedTransport(pool,JSON.parse(await read('database/seeds/bracu-2026-10-03.json')));
const date=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Dhaka',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
await engine.exec(`
  INSERT INTO drivers(name,license_number) VALUES('USB Driver','USB-01');
  INSERT INTO users(google_subject,name,email,role,driver_id,gender,gender_verified) VALUES
    ('usb-f','Test Student','female.student@g.bracu.ac.bd','student',NULL,'female',true),
    ('usb-m','Standing Student','male.student@g.bracu.ac.bd','student',NULL,'male',true),
    ('usb-d','USB Driver','driver.test@g.bracu.ac.bd','driver',1,NULL,false),
    ('usb-a','USB Authority','authority.test@g.bracu.ac.bd','authority',NULL,NULL,false);
  INSERT INTO buses(bus_number,capacity,standing_capacity) VALUES('USB-01',37,2);
  INSERT INTO routes(route_name,origin,destination) VALUES('USB Campus','City','Campus');
  INSERT INTO trips(bus_id,route_id,driver_id,travel_date,departure_time) VALUES(1,1,1,'${date}','06:30');
  INSERT INTO transport_drivers(name,staff_reference) VALUES('USB Driver','USB-01');
  INSERT INTO driver_schedule_links VALUES(1,1);
  INSERT INTO transport_buses(registration,name,capacity,standing_capacity) VALUES('USB-02','Schedule test',37,2);
  UPDATE transport_schedules SET active=true,verified=true,driver_id=1,bus_id=1,
    service_days=ARRAY[0,1,2,3,4,5,6],effective_from='${date}'
    WHERE source_key='01-A-inbound-first';
`);
let pending;
const app=createApp({
  config:{frontendUrl:origin,domain:'g.bracu.ac.bd',secret:randomBytes(48).toString('base64url'),
    cookieName:'__Host-bracu.usb',ttlMs:3600000,secure:true},
  pool,store:new session.MemoryStore(),tripCatalog:createBookingTripCatalog(pool,{}),
  clock:()=>new Date(date+'T05:00:00+06:00'),
  sendEmail:async ({url})=>{
    pending=new URLSearchParams(new URL(url).hash.slice(1)).get('email_token');
    if(!check) console.log('Test link ready. Press Enter to deliver it to the USB app.');
  }
});
const server=https.createServer({key,cert,minVersion:'TLSv1.2'},app);
await new Promise((resolve,reject)=>server.once('error',reject).listen(port,'127.0.0.1',resolve));
try {
  if(check) {
    let cookie='';
    async function call(path,status,body,method=body?'POST':'GET') {
      return new Promise((resolve,reject)=>{
        const req=https.request(origin+'/api/'+path,{ca:cert,method,
          headers:{Origin:origin,Cookie:cookie,'Content-Type':'application/json'}},res=>{
          let data='';
          res.on('data',chunk=>data+=chunk);
          res.on('end',()=>{
            if(res.statusCode!==status) return reject(Error(path+' returned '+res.statusCode));
            if(res.headers['set-cookie']) cookie=res.headers['set-cookie'][0].split(';')[0];
            resolve(data ? JSON.parse(data) : null);
          });
        });
        req.on('error',reject);
        req.end(body && JSON.stringify(body));
      });
    }
    async function login(email) {
      cookie='';
      await call('auth/email',202,{email:email+'@g.bracu.ac.bd'});
      await call('auth/email/verify',200,{token:pending});
      return (await call('auth/me',200)).role;
    }
    assert.equal(await login('female.student'),'student');
    const trips=await call('student/trips?date='+date,200);
    const schedule=trips.find(trip=>trip.scheduleId);
    assert.ok(schedule?.bookingOpen);
    await call('student/saved-route',200,{variantId:schedule.variantId},'PUT');
    assert.equal((await call('student/saved-route/ready',200)).booking.tripId,schedule.id);
    await call('student/saved-route',200,undefined,'DELETE');
    await call('student/bookings',201,{tripId:'1',travelDate:date,seatNumber:1});
    assert.equal(await login('driver.test'),'driver');
    assert.equal((await call('drivers/me/passengers',200))[0].passengers[0].seat,1);
    assert.equal(await login('authority.test'),'authority');
    await call('buses',200);
    console.log('HTTPS verified with three isolated accounts, saved route, booking and passenger lookup.');
  } else {
    device(['reverse','--no-rebind','tcp:9443','tcp:9443']);
    console.log('USB HTTPS ready. Test booking clock is 05:00 Dhaka. Type stop to finish.');
    const input=createInterface({input:process.stdin});
    for await(const line of input) {
      if(line.trim()==='stop') break;
      if(!pending || !/^[A-Za-z0-9_-]{43}$/.test(pending)) continue;
      // Pass the one-use fixture link to the explicit test component via stdin.
      device(['shell'], "am start -a android.intent.action.VIEW -n edu.bracu.bracu_transport.usbtest/edu.bracu.bracu_transport.MainActivity -d '"+origin+"/login#email_token="+pending+"'\n");
      pending=null;
    }
    device(['reverse','--remove','tcp:9443']);
  }
} finally {
  server.close();
  await engine.close();
}
