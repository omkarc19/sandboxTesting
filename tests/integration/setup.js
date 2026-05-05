const http = require('http');

const BASE_URL = `http://localhost:${process.env.PORT ?? 3000}`;
const HEALTH_TIMEOUT_MS = 10_000;

// Expose BASE_URL to every test file via a global
global.__SANDBOX_URL__ = BASE_URL;

function checkHealth(url) {
  return new Promise((resolve, reject) => {
    const req = http.get(`${url}/api/status`, { timeout: 5000 }, (res) => {
      let body = '';
      res.on('data', (chunk) => { body += chunk; });
      res.on('end', () => {
        try {
          const json = JSON.parse(body);
          json.status === 'ok' ? resolve() : reject(new Error(`Unexpected status: ${body}`));
        } catch {
          reject(new Error(`Non-JSON response: ${body}`));
        }
      });
    });
    req.on('error', reject);
    req.on('timeout', () => { req.destroy(); reject(new Error('Health check timed out')); });
  });
}

module.exports = async function globalSetup() {
  const deadline = Date.now() + HEALTH_TIMEOUT_MS;
  let lastError;
  while (Date.now() < deadline) {
    try {
      await checkHealth(BASE_URL);
      console.log(`\n[integration] Sandbox healthy at ${BASE_URL}`);
      return;
    } catch (err) {
      lastError = err;
      await new Promise((r) => setTimeout(r, 1000));
    }
  }
  throw new Error(`Sandbox at ${BASE_URL} not healthy: ${lastError?.message}`);
};
