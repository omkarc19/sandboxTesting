/** @type {import('jest').Config} */
module.exports = {
  testMatch: ['**/tests/integration/**/*.test.js'],
  globalSetup:    './tests/integration/setup.js',
  globalTeardown: './tests/integration/teardown.js',
  testTimeout: 30000,
  // Run serially — the sandbox is a single shared server process
  maxWorkers: 1,
};
