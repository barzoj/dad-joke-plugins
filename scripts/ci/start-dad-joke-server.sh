#!/usr/bin/env bash
# Clone/build dad-joke at the pinned commit and start cmd/server against CI MongoDB.
# Does not vendor server sources into this repository.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/versions.env"

need_cmd() { command -v "$1" >/dev/null || { echo "missing $1" >&2; exit 2; }; }
need_cmd git
need_cmd go
need_cmd curl
need_cmd make

WORKDIR="${DAD_JOKE_WORKDIR:-${ROOT}/.tmp/dad-joke}"
BASE_URL="${DAD_JOKE_BASE_URL:-http://127.0.0.1:8080}"
LISTEN_ADDR="${DAD_JOKE_HTTP_ADDR:-:8080}"
PUBLIC_BASE_URL="${DAD_JOKE_PUBLIC_BASE_URL:-http://127.0.0.1:8080}"
MONGODB_URI="${DAD_JOKE_MONGODB_URI:-mongodb://127.0.0.1:27017}"
MONGODB_DB="${DAD_JOKE_MONGODB_DATABASE:-dadjoke_plugins_ci}"

mkdir -p "$(dirname "${WORKDIR}")"
if [[ -d "${WORKDIR}/.git" ]]; then
  git -C "${WORKDIR}" fetch --depth 1 origin "${DAD_JOKE_COMMIT}"
  git -C "${WORKDIR}" checkout --force "${DAD_JOKE_COMMIT}"
else
  rm -rf "${WORKDIR}"
  git clone --filter=blob:none "${DAD_JOKE_REPO}" "${WORKDIR}"
  git -C "${WORKDIR}" checkout --force "${DAD_JOKE_COMMIT}"
fi

echo "dad-joke at $(git -C "${WORKDIR}" rev-parse HEAD)"

# Generate OpenAPI clients (required before build).
(
  cd "${WORKDIR}"
  make generate
  go build -o "${WORKDIR}/bin/server" ./cmd/server
)

PID_FILE="${ROOT}/.tmp/dad-joke-server.pid"
LOG_FILE="${ROOT}/.tmp/dad-joke-server.log"
mkdir -p "${ROOT}/.tmp"

if [[ -f "${PID_FILE}" ]]; then
  old="$(cat "${PID_FILE}" || true)"
  if [[ -n "${old}" ]] && kill -0 "${old}" 2>/dev/null; then
    kill "${old}" || true
    sleep 1
  fi
  rm -f "${PID_FILE}"
fi

export DAD_JOKE_MONGODB_URI="${MONGODB_URI}"
export DAD_JOKE_MONGODB_DATABASE="${MONGODB_DB}"
export DAD_JOKE_HTTP_ADDR="${LISTEN_ADDR}"
export DAD_JOKE_PUBLIC_BASE_URL="${PUBLIC_BASE_URL}"
export ALLOW_SIGNUP=true
export COOKIE_SECURE=false

nohup "${WORKDIR}/bin/server" >"${LOG_FILE}" 2>&1 &
echo $! >"${PID_FILE}"
echo "server pid $(cat "${PID_FILE}") log ${LOG_FILE}"

# Wait for healthz
deadline=$((SECONDS + 90))
while ((SECONDS < deadline)); do
  if curl -fsS "${BASE_URL%/}/healthz" | grep -q '"status":"ok"'; then
    echo "server ready at ${BASE_URL}"
    exit 0
  fi
  sleep 1
done
echo "server failed to become ready" >&2
tail -n 100 "${LOG_FILE}" >&2 || true
exit 1
