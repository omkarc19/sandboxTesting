/**
 * Extend this file with your app's real API routes.
 * The sandbox DB is clean on every run, so each test suite starts empty.
 */
const http  = require('http');
const https = require('https');

const BASE_URL = global.__SANDBOX_URL__;

function request(method, path, body) {
  return new Promise((resolve, reject) => {
    const url  = new URL(`${BASE_URL}${path}`);
    const lib  = url.protocol === 'https:' ? https : http;
    const data = body ? JSON.stringify(body) : null;

    const req = lib.request(
      {
        hostname: url.hostname,
        port:     url.port,
        path:     url.pathname + url.search,
        method,
        headers: {
          'Content-Type': 'application/json',
          ...(data ? { 'Content-Length': Buffer.byteLength(data) } : {}),
        },
        timeout: 10000,
      },
      (res) => {
        let raw = '';
        res.on('data', (c) => { raw += c; });
        res.on('end', () => {
          let json;
          try { json = JSON.parse(raw); } catch { json = raw; }
          resolve({ status: res.statusCode, body: json });
        });
      },
    );

    req.on('error', reject);
    if (data) req.write(data);
    req.end();
  });
}

// ── Example: replace these with your actual endpoints ────────────────────────

describe('API smoke tests', () => {
  test('GET /api/status returns ok', async () => {
    const res = await request('GET', '/api/status');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
  });

  // Add your routes here, e.g.:
  //
  // test('POST /api/users creates a user', async () => {
  //   const res = await request('POST', '/api/users', { name: 'Alice', email: 'alice@example.com' });
  //   expect(res.status).toBe(201);
  //   expect(res.body.id).toBeDefined();
  // });
  //
  // test('GET /api/users/:id returns user', async () => {
  //   const create = await request('POST', '/api/users', { name: 'Bob', email: 'bob@example.com' });
  //   const res    = await request('GET', `/api/users/${create.body.id}`);
  //   expect(res.status).toBe(200);
  //   expect(res.body.name).toBe('Bob');
  // });
});
