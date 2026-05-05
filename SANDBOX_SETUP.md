# PR Sandbox Setup

## Server prerequisites

Run once on the deploy server:

```bash
# 1. Install PM2 globally
npm install -g pm2
pm2 startup   # follow the printed command to enable boot persistence

# 2. Create the sandboxes directory
sudo mkdir -p /opt/sandboxes
sudo chown $(whoami): /opt/sandboxes

# 3. Clone your app at /opt/app
git clone git@github.com:your-org/your-app.git /opt/app

# 4. Make the script executable
chmod +x /opt/app/scripts/sandbox.sh
```

## GitHub repository secrets

| Secret | Value |
|---|---|
| `DEPLOY_HOST` | IP or hostname of your server |
| `DEPLOY_USER` | SSH user (e.g. `ubuntu`, `deploy`) |
| `DEPLOY_KEY` | Private SSH key (paste full PEM content) |
| `E2E_RUNNER_URL` | Base URL of your E2E suite runner (e.g. `https://e2e.internal`) |
| `E2E_API_TOKEN` | Bearer token for the E2E runner API |

Add the corresponding **public key** to `~/.ssh/authorized_keys` on the server.

## Your app's /api/status endpoint

The health check expects:

```json
{ "status": "ok", "version": "1.2.3" }
```

HTTP 200 + `Content-Type: application/json`.

## Port allocation

- Ports live in the range **3100–3999**.
- Each PR gets `3100 + (PR_number % 900)` on first run; the port is saved to
  `/opt/sandboxes/pr-<N>/.port` and reused on subsequent pushes.
- If that port is taken, the script walks up until it finds a free one.
- Up to 900 concurrent open PRs before conflicts are possible.

## Manual operations

```bash
# Inspect a running sandbox
bash scripts/sandbox.sh status <pr_number>

# Force-remove a sandbox
bash scripts/sandbox.sh down <pr_number>

# Remove all sandboxes whose PM2 process is gone
bash scripts/sandbox.sh cleanup 0   # pr_number is ignored for cleanup
```

## Running integration tests locally

```bash
# Point at any sandbox (or your local dev server)
PORT=3101 npx jest --config jest.integration.config.js --forceExit
```

## Adding integration tests

Edit `tests/integration/api.test.js`. Each test file gets:
- A fresh sandbox DB (SQLite, wiped between PR runs)
- `global.__SANDBOX_URL__` pre-set to `http://localhost:<PORT>`

## E2E runner API contract

The workflow POSTs to `$E2E_RUNNER_URL/run`:

```json
{
  "sandbox_url": "http://localhost:3142",
  "pr": 42,
  "branch": "feature/my-feature"
}
```

Expected response:

```json
{
  "passed": true,
  "report_url": "https://e2e.internal/reports/run-xyz"
}
```

If your runner returns a different shape, adjust the `e2e` step in
`.github/workflows/pr-sandbox.yml`.
