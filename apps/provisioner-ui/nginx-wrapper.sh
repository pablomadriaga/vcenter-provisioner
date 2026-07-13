#!/bin/sh

set -e

# --- Config ---
PROBE_INTERVAL="${PROBE_INTERVAL:-300}"
PROBE_MODE="${PROBE_MODE:-sample}"
PROBE_SAMPLE_COUNT="${PROBE_SAMPLE_COUNT:-3}"
PROBE_TARGETS="${PROBE_TARGETS:-}"
MONITORING_URL="${MONITORING_URL:-http://monitoring-service:8082}"

# --- Locate nginx binary inside Paketo layers ---
NGINX_BIN=""
for d in /layers/paketo-buildpacks_nginx/nginx/sbin /usr/sbin /usr/local/sbin /sbin; do
    if [ -x "$d/nginx" ]; then NGINX_BIN="$d/nginx"; break; fi
done
if [ -z "$NGINX_BIN" ]; then NGINX_BIN="$(command -v nginx || true)"; fi
if [ -z "$NGINX_BIN" ]; then echo "ERROR: nginx binary not found" >&2; exit 1; fi

NGINX_CONF="/workspace/nginx.conf"
NGINX_PREFIX="/workspace"

echo "[$(date '+%Y-%m-%d %H:%M:%S')] 🚀 Starting nginx with probe scheduler..."
echo "[$(date '+%Y-%m-%d %H:%M:%S')] 📡 Mode: ${PROBE_MODE}, Interval: ${PROBE_INTERVAL}s"
echo "[$(date '+%Y-%m-%d %H:%M:%S')] 📡 Using nginx: ${NGINX_BIN}"

# --- Resolve Paketo Go-template placeholders (if not already done by exec.d) ---
if [ -f "$NGINX_CONF" ] && grep -q '{{' "$NGINX_CONF" 2>/dev/null; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] 🔧 Resolving nginx.conf Paketo templates..."
    PORT="${PORT:-8080}"
    APP_ROOT="${APP_ROOT:-/workspace}"
    sed -i \
        -e "s/{{port}}/${PORT}/g" \
        -e "s|{{ env \"APP_ROOT\" }}|${APP_ROOT}|g" \
        "$NGINX_CONF"
fi

# --- Start probe scheduler in background ---
if [ -f "/workspace/probe-scheduler.sh" ]; then
    if [ -n "$PROBE_TARGETS" ]; then
        /workspace/probe-scheduler.sh "$PROBE_INTERVAL" "$MONITORING_URL" "$PROBE_MODE" "$PROBE_SAMPLE_COUNT" "$PROBE_TARGETS" &
    else
        /workspace/probe-scheduler.sh "$PROBE_INTERVAL" "$MONITORING_URL" "$PROBE_MODE" "$PROBE_SAMPLE_COUNT" &
    fi
    PROBE_PID=$!
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] 📡 Probe scheduler started (PID: $PROBE_PID)"
else
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ⚠️  Probe scheduler script not found, skipping..."
fi

# --- Cleanup ---
cleanup() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] 🛑 Shutting down..."
    if [ -n "${PROBE_PID:-}" ]; then
        kill "$PROBE_PID" 2>/dev/null || true
    fi
    "$NGINX_BIN" -s quit 2>/dev/null || true
    exit 0
}
trap cleanup TERM INT

# --- Start nginx in foreground ---
exec "$NGINX_BIN" -p "$NGINX_PREFIX" -c "$NGINX_CONF" -g "daemon off;"
