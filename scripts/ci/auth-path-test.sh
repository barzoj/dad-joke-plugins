#!/usr/bin/env bash
# Auth-path E2E against a local dad-joke server:
#  1) unauthenticated /mcp → 401 + WWW-Authenticate with OAuth resource metadata
#  2) valid PAT via Authorization Bearer (DAD_JOKE_PAT) works for tools/list
#  3) bad PAT is rejected (401)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

BASE_URL="${DAD_JOKE_BASE_URL:-http://127.0.0.1:8080}"
PAT="${DAD_JOKE_PAT:-}"

need_cmd curl
need_cmd python3

if [[ -z "${PAT}" ]]; then
  echo "DAD_JOKE_PAT is required for auth-path-test" >&2
  exit 2
fi

HDR="$(mktemp)"
BODY="$(mktemp)"
cleanup() { rm -f "${HDR}" "${BODY}"; }
trap cleanup EXIT

echo "==> unauthenticated MCP request expects 401 + WWW-Authenticate"
CODE=$(curl -sS -D "${HDR}" -o "${BODY}" -w '%{http_code}' -X POST "${BASE_URL%/}/mcp" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}')
if [[ "${CODE}" != "401" ]]; then
  echo "want 401, got ${CODE}" >&2
  cat "${BODY}" >&2 || true
  exit 1
fi

python3 - "${HDR}" <<'PY'
import sys
hdr = open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()
wa = None
for line in hdr:
    if line.lower().startswith("www-authenticate:"):
        wa = line.split(":", 1)[1].strip()
        break
if not wa:
    raise SystemExit("missing WWW-Authenticate header")
low = wa.lower()
if "resource_metadata" not in low and "bearer" not in low:
    raise SystemExit(f"WWW-Authenticate missing bearer/resource_metadata: {wa}")
# Prefer explicit resource_metadata pointer (RFC 9728) when OAuth is enabled.
if "resource_metadata" not in low:
    raise SystemExit(f"WWW-Authenticate must point at OAuth metadata via resource_metadata: {wa}")
if ".well-known" not in low and "oauth" not in low and "resource" not in low:
    raise SystemExit(f"WWW-Authenticate resource_metadata looks empty: {wa}")
print("unauthenticated 401 + WWW-Authenticate ok")
print("WWW-Authenticate:", wa)
PY

echo "==> valid PAT (DAD_JOKE_PAT / Authorization Bearer) tools/list"
CODE=$(curl -sS -o "${BODY}" -w '%{http_code}' -X POST "${BASE_URL%/}/mcp" \
  -H "Authorization: Bearer ${PAT}" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}')
if [[ "${CODE}" != "200" ]]; then
  echo "valid PAT want 200, got ${CODE}" >&2
  cat "${BODY}" >&2 || true
  exit 1
fi
python3 - "${BODY}" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
tools = (d.get("result") or d).get("tools") or []
if len(tools) < 1:
    raise SystemExit("valid PAT tools/list returned no tools")
print(f"valid PAT ok ({len(tools)} tools)")
PY

echo "==> bad PAT rejected"
BAD="dj_pat_$(python3 -c 'print("f"*64)')"
CODE=$(curl -sS -o "${BODY}" -w '%{http_code}' -X POST "${BASE_URL%/}/mcp" \
  -H "Authorization: Bearer ${BAD}" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/list","params":{}}')
if [[ "${CODE}" != "401" ]]; then
  echo "bad PAT want 401, got ${CODE}" >&2
  cat "${BODY}" >&2 || true
  exit 1
fi
echo "bad PAT 401 ok"

echo "auth-path-test passed"
