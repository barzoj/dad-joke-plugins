#!/usr/bin/env bash
# Negative fixtures for Cursor package validation must hard-fail cursor-validate.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

need_cmd python3
need_cmd cp
need_cmd mkdir

WORKDIR="${ROOT}/.tmp/cursor-negatives"
rm -rf "${WORKDIR}"
mkdir -p "${WORKDIR}"

good="${ROOT}/plugins/cursor"
validate="${ROOT}/scripts/ci/cursor-validate.sh"

clone_good() {
  local dest="$1"
  rm -rf "${dest}"
  mkdir -p "${dest}"
  cp -a "${good}/." "${dest}/"
}

expect_fail() {
  local label="$1"
  local dest="$2"
  local needle="$3"
  local out="${WORKDIR}/${label}.err"
  if CURSOR_PLUGIN_ROOT="${dest}" "${validate}" >"${WORKDIR}/${label}.out" 2>"${out}"; then
    echo "negative ${label}: expected validate to fail" >&2
    cat "${out}" >&2 || true
    exit 1
  fi
  if ! grep -Eqi "${needle}" "${out}"; then
    echo "negative ${label}: failure output missing expected pattern ${needle}" >&2
    cat "${out}" >&2 || true
    exit 1
  fi
  echo "negative ${label}: failed as expected"
}

# 1) Hardcoded bearer token in mcp.json must fail
dest="${WORKDIR}/fail-hardcoded-token"
clone_good "${dest}"
python3 - "${dest}/mcp.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
mcp = json.loads(p.read_text(encoding="utf-8"))
srv = mcp["mcpServers"]["dad-joke"]
srv["headers"] = {"Authorization": "Bearer dj_pat_" + ("ab" * 32)}
p.write_text(json.dumps(mcp, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "hardcoded-token" "${dest}" "hardcoded|token|headers|live token"

# 2) Non-MIT license metadata must fail
dest="${WORKDIR}/fail-non-mit"
clone_good "${dest}"
python3 - "${dest}/.cursor-plugin/plugin.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
plugin = json.loads(p.read_text(encoding="utf-8"))
plugin["license"] = "AGPL-3.0-only"
p.write_text(json.dumps(plugin, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "non-mit" "${dest}" "license must be MIT|AGPL"

# 3) Vendored AGPL / server file in plugin dir must fail
dest="${WORKDIR}/fail-vendored-agpl"
clone_good "${dest}"
mkdir -p "${dest}/cmd/server"
cat >"${dest}/cmd/server/main.go" <<'GO'
package main
// GNU AFFERO GENERAL PUBLIC LICENSE
func main() {}
GO
expect_fail "vendored-agpl" "${dest}" "vendored|AGPL|server"

# 4) Broken / non-hosted MCP URL must fail
dest="${WORKDIR}/fail-broken-url"
clone_good "${dest}"
python3 - "${dest}/mcp.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
mcp = json.loads(p.read_text(encoding="utf-8"))
mcp["mcpServers"]["dad-joke"]["url"] = "https://example.com/not-dad-joke/mcp"
p.write_text(json.dumps(mcp, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "broken-url" "${dest}" "exactly|mcp url"

# 5) Lookalike host must fail
dest="${WORKDIR}/fail-lookalike-host"
clone_good "${dest}"
python3 - "${dest}/mcp.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
mcp = json.loads(p.read_text(encoding="utf-8"))
evil = "https://" + "dj.barzoj.co" + ".evil.example.com/mcp"
mcp["mcpServers"]["dad-joke"]["url"] = evil
p.write_text(json.dumps(mcp, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "lookalike-host" "${dest}" "exactly|dj\.barzoj\.co"

# 6) Making Advanced PAT required must fail (OAuth primary)
dest="${WORKDIR}/fail-required-pat"
clone_good "${dest}"
python3 - "${dest}/.cursor-plugin/plugin.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
plugin = json.loads(p.read_text(encoding="utf-8"))
plugin["variables"]["required"] = ["DAD_JOKE_PAT"]
p.write_text(json.dumps(plugin, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "required-pat" "${dest}" "must not be required|OAuth"

echo "cursor-validate-negatives passed"
