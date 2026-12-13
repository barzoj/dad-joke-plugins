#!/usr/bin/env bash
# Run pinned Claude Code CLI plugin validate on marketplace and plugin.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

need_cmd npm
need_cmd npx

export npm_config_yes=true

echo "Installing @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION} (pinned)"
npm install --no-save --no-package-lock "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}"

CLAUDE="${ROOT}/node_modules/.bin/claude"
if [[ ! -x "${CLAUDE}" ]]; then
  echo "claude binary missing after install" >&2
  exit 1
fi

echo "==> claude plugin validate marketplace"
"${CLAUDE}" plugin validate "${ROOT}"

echo "==> claude plugin validate plugin"
"${CLAUDE}" plugin validate "${ROOT}/plugins/dad-joke"

echo "claude-validate passed"
