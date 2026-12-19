'use strict';

const test = require('node:test');
const assert = require('node:assert');
const app = require('../server');

let server;
let baseUrl;

test.before(async () => {
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

test.after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

test('GET /health returns UP', async () => {
  const res = await fetch(`${baseUrl}/health`);
  assert.strictEqual(res.status, 200);
  const body = await res.json();
  assert.strictEqual(body.status, 'UP');
});

test('GET /api/info returns app metadata', async () => {
  const res = await fetch(`${baseUrl}/api/info`);
  assert.strictEqual(res.status, 200);
  const body = await res.json();
  assert.strictEqual(body.name, 'devops-demo-app');
});

test('GET / returns the landing page', async () => {
  const res = await fetch(baseUrl);
  assert.strictEqual(res.status, 200);
  assert.match(await res.text(), /DevOps Demo App/);
});
