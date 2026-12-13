#!/usr/bin/env bash
# Shared helpers for CI harness scripts.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/versions.env"

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing required command: $1" >&2
    exit 2
  }
}

json_field() {
  local raw="$1"
  local expr="$2"
  python3 -c "import json,sys; d=json.loads(sys.argv[1]); print(${expr})" "${raw}"
}

wait_http_ok() {
  local url="$1"
  local timeout_secs="${2:-90}"
  local deadline=$((SECONDS + timeout_secs))
  local code=""
  while ((SECONDS < deadline)); do
    code=$(curl -sS -o /tmp/dj-plugins-health.json -w '%{http_code}' "${url}" || true)
    if [[ "${code}" == "200" ]]; then
      return 0
    fi
    sleep 1
  done
  echo "not ready after ${timeout_secs}s: ${url} (last code=${code:-none})" >&2
  exit 1
}

mcp_post() {
  local base="$1"
  local auth_header="$2"
  local body="$3"
  local out="${4:-/tmp/dj-plugins-mcp.json}"
  local args=(-sS -o "${out}" -w '%{http_code}' -X POST "${base%/}/mcp"
    -H 'Content-Type: application/json'
    -H 'Accept: application/json, text/event-stream'
    -d "${body}")
  if [[ -n "${auth_header}" ]]; then
    args+=(-H "Authorization: ${auth_header}")
  fi
  curl "${args[@]}"
}
