'use strict';

const express = require('express');
const os = require('os');

const app = express();
const PORT = parseInt(process.env.PORT, 10) || 3000;
const VERSION = process.env.APP_VERSION || 'dev';
const startedAt = new Date();

app.disable('x-powered-by');

app.get('/', (req, res) => {
  res.type('html').send(`<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>DevOps Demo App</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 640px; margin: 4rem auto; padding: 0 1rem; color: #222; }
    code { background: #f2f2f2; padding: 2px 6px; border-radius: 4px; }
    .ok { color: #1a7f37; font-weight: 600; }
  </style>
</head>
<body>
  <h1>DevOps Demo App</h1>
  <p class="ok">Deployed by Jenkins, served from Nexus, proxied by Nginx.</p>
  <ul>
    <li>Version (build): <code>${VERSION}</code></li>
    <li>Container: <code>${os.hostname()}</code></li>
    <li>Started: <code>${startedAt.toISOString()}</code></li>
  </ul>
  <p>Endpoints: <code>/health</code>, <code>/api/info</code></p>
</body>
</html>`);
});

app.get('/health', (req, res) => {
  res.status(200).json({
    status: 'UP',
    version: VERSION,
    uptimeSeconds: Math.round(process.uptime()),
  });
});

app.get('/api/info', (req, res) => {
  res.json({
    name: 'devops-demo-app',
    version: VERSION,
    hostname: os.hostname(),
    node: process.version,
    startedAt: startedAt.toISOString(),
  });
});

module.exports = app;

if (require.main === module) {
  const server = app.listen(PORT, '0.0.0.0', () => {
    console.log(`devops-demo-app ${VERSION} listening on port ${PORT}`);
  });

  const shutdown = (signal) => {
    console.log(`${signal} received, shutting down`);
    server.close(() => process.exit(0));
  };
  process.on('SIGTERM', () => shutdown('SIGTERM'));
  process.on('SIGINT', () => shutdown('SIGINT'));
}
