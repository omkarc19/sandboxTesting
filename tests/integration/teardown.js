module.exports = async function globalTeardown() {
  // Nothing to close — the sandbox server is managed by PM2, not this process.
  console.log('\n[integration] Tests complete.');
};
