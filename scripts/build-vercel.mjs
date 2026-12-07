import { spawnSync } from 'node:child_process';

// Schema migrations are run separately through the approved release process.
const build = spawnSync(process.platform === 'win32' ? 'npm.cmd' : 'npm', ['run', 'build'], {
  stdio: 'inherit', env: process.env, shell: process.platform === 'win32'
});
process.exit(build.status || (build.error ? 1 : 0));
