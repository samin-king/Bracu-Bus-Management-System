import test from 'node:test';
import assert from 'node:assert/strict';
import {randomBytes,scryptSync} from 'node:crypto';
import session from 'express-session';
import request from 'supertest';
import {loadAuthConfig} from '../src/config/auth.js';
import {createApp} from '../src/app.js';
const salt=randomBytes(16).toString('hex'),password='Only-for-local-demo-42';
const env={NODE_ENV:'development',DATABASE_URL:'postgresql://local:local@127.0.0.1:55432/local',FRONTEND_URL:'http://192.168.0.103:5173',SESSION_SECRET:'local-demo-test-secret-more-than-32-characters',LOCAL_DEMO_LOGIN:'true',LOCAL_DEMO_EMAIL:'student.test@g.bracu.ac.bd',LOCAL_DEMO_PASSWORD_HASH:salt+':'+scryptSync(password,salt,64).toString('hex')};
test('local demo requires explicit opt-in, private frontend and loopback database and rejects production',()=>{
 assert.equal(loadAuthConfig(env).localDemoLogin,true);
 for(const update of [{NODE_ENV:'production'},{TRUST_PROXY:'true'},{DEV_DIRECT_LOGIN:'true'},{DEV_EMAIL_LOGIN:'true'},{VERCEL:'1'},{DATABASE_URL:'postgresql://local:local@remote.example/local'},{FRONTEND_URL:'https://public.example'},{LOCAL_DEMO_PASSWORD_HASH:''}])assert.throws(()=>loadAuthConfig({...env,...update}));
 assert.equal(loadAuthConfig({...env,LOCAL_DEMO_LOGIN:'false'}).localDemoLogin,false);
});
test('local password uses existing account role, rotates a server session and never creates or promotes users',async()=>{
 const config=loadAuthConfig(env),queries=[];
 const user={id:1,name:'Local Student',email:env.LOCAL_DEMO_EMAIL,role:'student'};
 const pool={async query(sql){queries.push(sql);if(sql.startsWith('SELECT id FROM users'))return {rows:[{id:1}]};if(sql.startsWith('SELECT * FROM users'))return {rows:[user]};throw new Error('Unexpected write or query: '+sql);}};
 const app=createApp({config,pool,store:new session.MemoryStore()});
 const login=(body,origin=config.frontendUrl)=>request(app).post('/api/auth/development/password-login').set('Origin',origin).send(body);
 await login({email:user.email,password:'incorrect-password'}).expect(401);
 await login({email:'admin.transport@g.bracu.ac.bd',password}).expect(401);
 await login({email:user.email,password},'http://evil.example').expect(403);
 const response=await login({email:user.email,password,role:'admin'}).expect(200);assert.equal(response.body.user.role,'student');assert.ok(response.headers['set-cookie']);
 await request(app).get('/api/auth/me').set('Cookie',response.headers['set-cookie']).expect(200);
 assert.ok(queries.every(sql=>sql.startsWith('SELECT')));
 const disabled=createApp({config:{...config,localDemoLogin:false},pool,store:new session.MemoryStore()});
 await request(disabled).post('/api/auth/development/password-login').send({email:user.email,password}).expect(404);
});

test('desktop email-only login requires localhost Host, localhost Origin and configured account; LAN cannot use it',async()=>{
 const config=loadAuthConfig({...env,LOCAL_DESKTOP_LOGIN:'true'});
 const user={id:1,name:'Local Student',email:env.LOCAL_DEMO_EMAIL,role:'student'};
 const pool={async query(sql){if(sql.startsWith('SELECT id FROM users'))return {rows:[{id:1}]};if(sql.startsWith('SELECT * FROM users'))return {rows:[user]};throw new Error('Unexpected query');}};
 const app=createApp({config,pool,store:new session.MemoryStore()});
 const login=(host,origin,email=user.email)=>request(app).post('/api/auth/development/email-login').set('Host',host).set('Origin',origin).send({email});
 const response=await login('localhost:5173','http://localhost:5173').expect(200);assert.equal(response.body.user.role,'student');
 await login('192.168.0.103:5173','http://192.168.0.103:5173').expect(403);
 await login('192.168.0.103:5173','http://localhost:5173').expect(403);
 await login('localhost:5173','http://192.168.0.103:5173').expect(403);
 await login('localhost:5173','http://localhost:5173','admin.transport@g.bracu.ac.bd').expect(401);
 await request(app).post('/api/auth/logout').set('Origin','http://localhost:5173').set('Cookie',response.headers['set-cookie']).expect(204);
 await request(app).post('/api/auth/logout').set('Origin','http://evil.example').expect(403);
 assert.throws(()=>loadAuthConfig({...env,LOCAL_DEMO_LOGIN:'false',LOCAL_DESKTOP_LOGIN:'true'}));
});
