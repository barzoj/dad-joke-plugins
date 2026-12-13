#!/usr/bin/env bash
# Public-repo hygiene + secrets/token-pattern scan.
# Fails the build on forbidden words, secret material, unexpected hosts, or live tokens.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "${ROOT}"

# Forbidden words reconstructed at runtime so this file stays sterile.
FORBIDDEN_WORDS=(
  "$(printf '%s' 'aG9tZQ==' | base64 -d)"       # h***
  "$(printf '%s' 'aWRkcWQ=' | base64 -d)"       # i****
  "$(printf '%s' 'a2lk' | base64 -d)"           # k**
  "$(printf '%s' 'ZGFkZHk=' | base64 -d)"       # d****
)

# Cloud vendor / infra markers (generic; keep this list sterile).
CLOUD_MARKERS=(
  "$(printf '%s' 'YXdz' | base64 -d)"
  "$(printf '%s' 'Z2Nw' | base64 -d)"
  "$(printf '%s' 'YXp1cmU=' | base64 -d)"
  "$(printf '%s' 'ZGlnaXRhbG9jZWFu' | base64 -d)"
  "$(printf '%s' 'Y2xvdWRmbGFyZQ==' | base64 -d)"
  "$(printf '%s' 'bGluZGVvZA==' | base64 -d)"
)

SELF_HOSTED_RUNNER="$(printf '%s' 'c2VsZi1ob3N0ZWQ=' | base64 -d)"

mapfile -t FILES < <(
  find . -type f \
    ! -path './.git/*' \
    ! -path './.tmp/*' \
    ! -path './node_modules/*' \
    ! -name '*.png' ! -name '*.jpg' ! -name '*.jpeg' ! -name '*.gif' \
    ! -name '*.webp' ! -name '*.ico' ! -name '*.zip' ! -name '*.gz' \
    ! -name '*.tar' ! -name '*.woff*' ! -name '*.pdf' \
    | sort
)

FAIL=0
report() {
  local file="$1" line="$2" why="$3"
  printf 'HYGIENE: %s:%s: %s\n' "${file}" "${line}" "${why}" >&2
  FAIL=1
}

for f in "${FILES[@]}"; do
  for w in "${FORBIDDEN_WORDS[@]}"; do
    if grep -nEi "(^|[^A-Za-z0-9_])${w}([^A-Za-z0-9_]|$)" -- "${f}" >/dev/null 2>&1; then
      while IFS=: read -r ln _; do
        report "${f}" "${ln}" "forbidden word"
      done < <(grep -nEi "(^|[^A-Za-z0-9_])${w}([^A-Za-z0-9_]|$)" -- "${f}" || true)
    fi
  done

  for w in "${CLOUD_MARKERS[@]}"; do
    if grep -nEi "(^|[^A-Za-z0-9_])${w}([^A-Za-z0-9_]|$)" -- "${f}" >/dev/null 2>&1; then
      while IFS=: read -r ln _; do
        report "${f}" "${ln}" "cloud/infra vendor marker"
      done < <(grep -nEi "(^|[^A-Za-z0-9_])${w}([^A-Za-z0-9_]|$)" -- "${f}" || true)
    fi
  done

  if grep -nEi "(^|[^A-Za-z0-9_])${SELF_HOSTED_RUNNER}([^A-Za-z0-9_]|$)" -- "${f}" >/dev/null 2>&1; then
    while IFS=: read -r ln _; do
      report "${f}" "${ln}" "forbidden runner wording"
    done < <(grep -nEi "(^|[^A-Za-z0-9_])${SELF_HOSTED_RUNNER}([^A-Za-z0-9_]|$)" -- "${f}" || true)
  fi

  # Private IPv4 (loopback 127.0.0.1 / ::1 allowed for local harness only).
  if grep -nE '([^0-9]|^)(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[0-1])\.[0-9]{1,3}\.[0-9]{1,3}|169\.254\.[0-9]{1,3}\.[0-9]{1,3})([^0-9]|$)' -- "${f}" >/dev/null 2>&1; then
    while IFS=: read -r ln _; do
      report "${f}" "${ln}" "private/link-local IPv4"
    done < <(grep -nE '([^0-9]|^)(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[0-1])\.[0-9]{1,3}\.[0-9]{1,3}|169\.254\.[0-9]{1,3}\.[0-9]{1,3})([^0-9]|$)' -- "${f}" || true)
  fi

  # Non-example https hosts other than the hosted-offer default.
  if grep -nEi 'https?://[A-Za-z0-9._-]+' -- "${f}" >/dev/null 2>&1; then
    while IFS=: read -r ln content; do
      python3 - "$f" "$ln" "$content" <<'PY' || FAIL=1
import re, sys
path, line, content = sys.argv[1], sys.argv[2], sys.argv[3]
allowed = {
    "dj.barzoj.co",
    "github.com",
    "raw.githubusercontent.com",
    "code.claude.com",
    "claude.com",
    "docs.anthropic.com",
    "registry.modelcontextprotocol.io",
    "static.modelcontextprotocol.io",
    "registry.npmjs.org",
    "www.npmjs.com",
    "example.com",
    "example.org",
    "developers.openai.com",
    "agent-plugins.org",
    "json-schema.org",
    "www.w3.org",
    "cursor.com",
    "docs.cursor.com",
    "www.cursor.com",
}
# Local harness loopback is allowed in scripts/CI only.
loopback_ok = path.startswith("./scripts/") or path.startswith("./.github/") or path.startswith("./fixtures/")
for m in re.finditer(r"https?://([^/\s\"'`>]+)", content, re.I):
    host = m.group(1).split(":")[0].lower()
    if host in ("127.0.0.1", "localhost", "::1"):
        if not loopback_ok:
            print(f"HYGIENE: {path}:{line}: loopback host outside harness", file=sys.stderr)
            sys.exit(1)
        continue
    # Strip trailing punctuation
    host = host.rstrip(").,;")
    if host in allowed:
        continue
    if host.endswith(".example.com") or host.endswith(".example.org"):
        continue
    print(f"HYGIENE: {path}:{line}: unexpected host {host}", file=sys.stderr)
    sys.exit(1)
PY
    done < <(grep -nEi 'https?://[A-Za-z0-9._-]+' -- "${f}" || true)
  fi

  # Secret / key material.
  if grep -nE 'BEGIN (RSA |OPENSSH |EC |OPENPGP )?PRIVATE KEY|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}' -- "${f}" >/dev/null 2>&1; then
    while IFS=: read -r ln _; do
      report "${f}" "${ln}" "secret/key material"
    done < <(grep -nE 'BEGIN (RSA |OPENSSH |EC |OPENPGP )?PRIVATE KEY|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}' -- "${f}" || true)
  fi

  # Live Dad Joke token literals (32+ hex).
  if grep -nE 'dj_(pat|agt|ses|oat|ort)_[0-9a-fA-F]{32,}' -- "${f}" >/dev/null 2>&1; then
    while IFS=: read -r ln _; do
      report "${f}" "${ln}" "committed live token literal"
    done < <(grep -nE 'dj_(pat|agt|ses|oat|ort)_[0-9a-fA-F]{32,}' -- "${f}" || true)
  fi
done

if [[ "${FAIL}" -ne 0 ]]; then
  echo "hygiene-scan failed" >&2
  exit 1
fi
echo "hygiene-scan passed (${#FILES[@]} files)"
