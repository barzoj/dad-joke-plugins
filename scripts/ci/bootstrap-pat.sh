#!/usr/bin/env bash
# Register a throwaway parent and print a PAT on stdout (for CI harness only).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

BASE_URL="${DAD_JOKE_BASE_URL:-http://127.0.0.1:8080}"

need_cmd curl
need_cmd python3

SUFFIX="$(python3 -c 'import uuid; print(uuid.uuid4().hex[:10])')"
EMAIL="plugins-ci-${SUFFIX}@example.com"
PASSWORD="Plugins!${SUFFIX}Aa1"
TENANT="plugins-ci-${SUFFIX}"

REG=$(curl -sS -X POST "${BASE_URL%/}/v1/auth/register" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"${EMAIL}\",\"password\":\"${PASSWORD}\",\"tenant_name\":\"${TENANT}\"}")
SESSION=$(json_field "${REG}" 'd["access_token"]')
case "${SESSION}" in
  dj_ses_*) ;;
  *) echo "unexpected session token" >&2; echo "${REG}" >&2; exit 1 ;;
esac

PAT_BODY=$(curl -sS -X POST "${BASE_URL%/}/v1/api-keys" \
  -H "Authorization: Bearer ${SESSION}" \
  -H 'Content-Type: application/json' \
  -d '{"name":"plugins-ci"}')
PAT=$(json_field "${PAT_BODY}" 'd["token"]')
case "${PAT}" in
  dj_pat_*) ;;
  *) echo "unexpected pat" >&2; echo "${PAT_BODY}" >&2; exit 1 ;;
esac

# stdout: PAT only (captured by CI). stderr stays quiet aside from errors.
printf '%s' "${PAT}"
