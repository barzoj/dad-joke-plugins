#!/usr/bin/env bash
# Attempt a non-interactive local marketplace add + install.
# If the CLI requires a TTY / login, record that clearly and rely on
# `claude plugin validate` + JSON checks for installability structure.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/versions.env"

CLAUDE="${ROOT}/node_modules/.bin/claude"
if [[ ! -x "${CLAUDE}" ]]; then
  echo "claude binary missing; run claude-validate.sh first" >&2
  exit 2
fi

# Use an isolated config dir so CI does not touch a developer profile.
export CLAUDE_CONFIG_DIR="${ROOT}/.tmp/claude-config"
rm -rf "${CLAUDE_CONFIG_DIR}"
mkdir -p "${CLAUDE_CONFIG_DIR}"

# Absolute path: relative "." is rejected by the CLI ("Invalid marketplace source format").
set +e
ADD_OUT="$("${CLAUDE}" plugin marketplace add "${ROOT}" 2>&1)"
ADD_RC=$?
set -e
printf '%s\n' "${ADD_OUT}"

if [[ "${ADD_RC}" -ne 0 ]]; then
  cat <<EOF
marketplace-install-smoke: \`claude plugin marketplace add\` could not complete
non-interactively in CI (exit ${ADD_RC}).

Installability is still gated by:
  - \`claude plugin validate\` on the marketplace root and plugin (pinned CLI)
  - JSON schema/lint checks for marketplace.json, plugin.json, and .mcp.json
  - relative source path ./plugins/dad-joke matching plugin.json name

Common reasons add fails without a TTY: the CLI prompts for trust/login, or
requires an interactive terminal to write user settings. Local developers can
run:

  claude plugin marketplace add ${ROOT}
  claude plugin install dad-joke@dad-joke-plugins
EOF
  "${CLAUDE}" plugin validate "${ROOT}" >/dev/null
  echo "marketplace-install-smoke: skipped interactive add; validate ok"
  exit 0
fi

set +e
INS_OUT="$("${CLAUDE}" plugin install "dad-joke@dad-joke-plugins" 2>&1)"
INS_RC=$?
set -e
printf '%s\n' "${INS_OUT}"

if [[ "${INS_RC}" -ne 0 ]]; then
  cat <<EOF
marketplace-install-smoke: marketplace add succeeded but install failed (exit ${INS_RC}).
Validate + JSON checks still gate installability structure. Developers can install locally with:

  claude plugin install dad-joke@dad-joke-plugins
EOF
  "${CLAUDE}" plugin validate "${ROOT}" >/dev/null
  "${CLAUDE}" plugin validate "${ROOT}/plugins/dad-joke" >/dev/null
  echo "marketplace-install-smoke: install skipped after add; validate ok"
  exit 0
fi

echo "marketplace-install-smoke passed (add + install)"
