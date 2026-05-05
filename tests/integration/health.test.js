const http = require('http');

const BASE_URL = global.__SANDBOX_URL__;

function get(path) {
  return new Promise((resolve, reject) => {
    http.get(`${BASE_URL}${path}`, { timeout: 10000 }, (res) => {
      let body = '';
      res.on('data', (c) => { body += c; });
      res.on('end', () => resolve({ status: res.statusCode, body, headers: res.headers }));
    }).on('error', reject);
  });
}

describe('GET /api/status', () => {
  let res;

  beforeAll(async () => {
    res = await get('/api/status');
  });

  test('returns 200', () => {
    expect(res.status).toBe(200);
  });

  test('returns JSON', () => {
    expect(res.headers['content-type']).toMatch(/application\/json/);
  });

  test('body has status=ok', () => {
    const json = JSON.parse(res.body);
    expect(json.status).toBe('ok');
  });

  test('body includes version', () => {
    const json = JSON.parse(res.body);
    expect(json.version).toBeDefined();
  });
});
