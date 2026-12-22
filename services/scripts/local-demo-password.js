import {randomBytes,scryptSync} from 'node:crypto';
// Run locally; output is private configuration, never a public build variable.
const password=randomBytes(12).toString('base64url'),salt=randomBytes(16).toString('hex');
console.log('LOCAL_DEMO_PASSWORD_HASH='+salt+':'+scryptSync(password,salt,64).toString('hex'));
console.log('Local demo password: '+password);
