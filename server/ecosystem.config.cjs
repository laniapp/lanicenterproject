/**
 * PM2 cluster config — free multi-core capacity on one machine.
 *
 * Usage:
 *   cd server && npm run build && npm run start:pm2
 *
 * Env:
 *   PM2_INSTANCES  — number or "max" (default 4; safer with Neon pooler)
 *   PORT           — HTTP port (default 3000)
 *
 * Cron/schedulers run only on instance 0 (see server.ts).
 */
module.exports = {
  apps: [
    {
      name: 'lanicenter-api',
      script: 'dist/server.js',
      instances: process.env.PM2_INSTANCES || 4,
      exec_mode: 'cluster',
      env: {
        NODE_ENV: 'production'
      },
      max_memory_restart: '1G',
      kill_timeout: 5000,
      listen_timeout: 10000,
      exp_backoff_restart_delay: 200
    }
  ]
};
