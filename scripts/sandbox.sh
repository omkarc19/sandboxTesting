#!/usr/bin/env bash
# sandbox.sh up|down|status|cleanup <pr_number> [branch]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ACTION="${1:?Usage: sandbox.sh up|down|status|cleanup <pr_number> [branch]}"
PR_NUMBER="${2:?PR number required}"
BRANCH="${3:-}"

SANDBOXES_DIR="/opt/sandboxes"
WORKTREE_DIR="$SANDBOXES_DIR/pr-$PR_NUMBER"
PORT_FILE="$WORKTREE_DIR/.port"
PM2_APP="sandbox-pr-$PR_NUMBER"
BASE_PORT=3100

# ── helpers ───────────────────────────────────────────────────────────────────

log() { echo "[sandbox pr-$PR_NUMBER] $*"; }

find_free_port() {
  # Reuse the already-assigned port for this PR if it exists
  if [[ -f "$PORT_FILE" ]]; then
    cat "$PORT_FILE"
    return
  fi

  # Derive a starting port from the PR number (mod 900 keeps us in 3100–3999)
  local port=$((BASE_PORT + (PR_NUMBER % 900)))
  local limit=$((BASE_PORT + 999))

  while ss -tln 2>/dev/null | awk '{print $4}' | grep -q ":$port$"; do
    port=$((port + 1))
    if [[ $port -gt $limit ]]; then
      echo "ERROR: No free ports in range $BASE_PORT–$limit" >&2
      exit 1
    fi
  done
  echo "$port"
}

wait_for_health() {
  local url="$1"
  local timeout="${2:-90}"
  local elapsed=0
  log "Waiting for health at $url (timeout: ${timeout}s)"
  while [[ $elapsed -lt $timeout ]]; do
    local body
    body=$(curl -sf --max-time 5 "$url" 2>/dev/null || true)
    # Real health check: must return JSON with status=ok
    if echo "$body" | grep -q '"status"\s*:\s*"ok"'; then
      log "Health check passed"
      return 0
    fi
    sleep 3
    elapsed=$((elapsed + 3))
  done
  log "ERROR: Health check timed out after ${timeout}s"
  pm2 logs "$PM2_APP" --lines 30 --nostream 2>/dev/null || true
  return 1
}

# ── commands ──────────────────────────────────────────────────────────────────

cmd_up() {
  [[ -z "$BRANCH" ]] && { echo "Branch required for 'up'"; exit 1; }

  mkdir -p "$SANDBOXES_DIR"

  if [[ -d "$WORKTREE_DIR" ]]; then
    log "Updating worktree for branch $BRANCH"
    git -C "$WORKTREE_DIR" fetch origin
    git -C "$WORKTREE_DIR" checkout "$BRANCH"
    git -C "$WORKTREE_DIR" reset --hard "origin/$BRANCH"
  else
    log "Creating worktree for branch $BRANCH"
    git -C "$REPO_ROOT" worktree add "$WORKTREE_DIR" "$BRANCH"
  fi

  local port
  port=$(find_free_port)
  echo "$port" > "$PORT_FILE"
  log "Using port $port"

  local db_path="$WORKTREE_DIR/sandbox-pr${PR_NUMBER}.db"

  log "Installing dependencies"
  cd "$WORKTREE_DIR"
  npm ci --prefer-offline --quiet

  # Delete and recreate to guarantee env vars are fresh on re-runs
  if pm2 describe "$PM2_APP" &>/dev/null; then
    log "Removing stale PM2 process"
    pm2 delete "$PM2_APP"
  fi

  log "Starting PM2 app $PM2_APP on port $port"
  PORT="$port" \
  DATABASE_URL="sqlite:$db_path" \
  NODE_ENV="test" \
  PR_NUMBER="$PR_NUMBER" \
  pm2 start npm \
    --name "$PM2_APP" \
    --cwd "$WORKTREE_DIR" \
    -- start

  pm2 save --force

  wait_for_health "http://localhost:$port/api/status" 90

  log "Sandbox ready"
  # These lines are parsed by the GitHub Actions step
  echo "SANDBOX_URL=http://localhost:$port"
  echo "SANDBOX_PORT=$port"
}

cmd_down() {
  log "Tearing down sandbox"

  if pm2 describe "$PM2_APP" &>/dev/null; then
    pm2 delete "$PM2_APP"
    pm2 save --force
  fi

  if git -C "$REPO_ROOT" worktree list | grep -q "$WORKTREE_DIR"; then
    git -C "$REPO_ROOT" worktree remove --force "$WORKTREE_DIR"
  elif [[ -d "$WORKTREE_DIR" ]]; then
    rm -rf "$WORKTREE_DIR"
  fi

  log "Sandbox destroyed"
}

cmd_status() {
  if [[ -f "$PORT_FILE" ]]; then
    local port
    port=$(cat "$PORT_FILE")
    local running="no"
    pm2 describe "$PM2_APP" &>/dev/null && running="yes"
    echo "PR: $PR_NUMBER | Port: $port | PM2 running: $running"
    if [[ "$running" == "yes" ]]; then
      curl -sf "http://localhost:$port/api/status" || echo "(unhealthy)"
    fi
  else
    echo "PR: $PR_NUMBER | No sandbox found"
  fi
}

cmd_cleanup() {
  log "Scanning for stale sandboxes"
  for dir in "$SANDBOXES_DIR"/pr-*/; do
    [[ -d "$dir" ]] || continue
    local pr
    pr=$(basename "$dir" | sed 's/pr-//')
    local app="sandbox-pr-$pr"
    if ! pm2 describe "$app" &>/dev/null; then
      log "Removing stale sandbox for PR $pr"
      git -C "$REPO_ROOT" worktree remove --force "$dir" 2>/dev/null \
        || rm -rf "$dir"
    fi
  done
  log "Cleanup done"
}

# ── dispatch ──────────────────────────────────────────────────────────────────

case "$ACTION" in
  up)      cmd_up ;;
  down)    cmd_down ;;
  status)  cmd_status ;;
  cleanup) cmd_cleanup ;;
  *)       echo "Unknown action: $ACTION. Use: up|down|status|cleanup"; exit 1 ;;
esac
