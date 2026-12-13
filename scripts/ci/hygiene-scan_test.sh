#!/usr/bin/env bash
# Self-test: secrets/token fixture must make hygiene-scan fail.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "${ROOT}"

FIX_DIR="${ROOT}/fixtures/hygiene-fail"
mkdir -p "${FIX_DIR}"
FIX="${FIX_DIR}/leaked-token.txt"

cleanup() {
  rm -f "${FIX}"
}
trap cleanup EXIT

# A fake live token pattern (not a real credential).
printf 'token=dj_pat_%s\n' "$(printf 'a%.0s' {1..64})" >"${FIX}"

if "${ROOT}/scripts/ci/hygiene-scan.sh" >/tmp/hygiene-selftest.out 2>/tmp/hygiene-selftest.err; then
  echo "expected hygiene-scan to fail on fixtures/hygiene-fail token" >&2
  cat /tmp/hygiene-selftest.err >&2 || true
  exit 1
fi

if ! grep -q 'committed live token literal\|HYGIENE:' /tmp/hygiene-selftest.err; then
  echo "hygiene-scan failed but without expected token finding" >&2
  cat /tmp/hygiene-selftest.err >&2 || true
  exit 1
fi

# Remove fixture and confirm clean tree passes.
cleanup
trap - EXIT
"${ROOT}/scripts/ci/hygiene-scan.sh" >/dev/null

echo "hygiene-scan_test passed"
