import {scryptSync,timingSafeEqual} from 'node:crypto';
export function localDemoEnabled(env){
 if(env.LOCAL_DEMO_LOGIN!=='true')return false;
 if(env.NODE_ENV!=='development'||env.VERCEL==='1'||env.TRUST_PROXY==='true'||env.DEV_DIRECT_LOGIN==='true'||env.DEV_EMAIL_LOGIN==='true')throw new Error('Local demo login requires local development');
 const db=new URL(env.DATABASE_URL),front=new URL(env.FRONTEND_URL);
 const host=front.hostname;
 const privateHost=['localhost','127.0.0.1','[::1]'].includes(host)||/^10\.(\d{1,3}\.){2}\d{1,3}$/.test(host)||/^192\.168\.\d{1,3}\.\d{1,3}$/.test(host)||/^172\.(1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}$/.test(host);
 if(!['postgres:','postgresql:'].includes(db.protocol)||!['localhost','127.0.0.1','[::1]'].includes(db.hostname)||!privateHost||!['http:','https:'].includes(front.protocol)||front.username||front.password)throw new Error('Local demo login requires a loopback database and local/private frontend');
 if(!/^[a-z]+(?:\.[a-z]+){0,7}@g\.bracu\.ac\.bd$/.test(env.LOCAL_DEMO_EMAIL||'')||!/^[a-f0-9]{32}:[a-f0-9]{128}$/.test(env.LOCAL_DEMO_PASSWORD_HASH||''))throw new Error('Configure local demo account email and salted password hash');
 return true;
}
export function verifyLocalDemoPassword(password,hash){
 if(typeof password!=='string'||password.length<10||password.length>256||!hash)return false;
 const [salt,expected]=hash.split(':');if(!salt||!expected)return false;
 const actual=scryptSync(password,salt,64),target=Buffer.from(expected,'hex');
 return target.length===actual.length&&timingSafeEqual(actual,target);
}
