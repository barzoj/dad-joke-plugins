#!/usr/bin/env bash
# Negative fixtures for ChatGPT package validation must hard-fail chatgpt-validate.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

need_cmd python3
need_cmd cp
need_cmd mkdir

WORKDIR="${ROOT}/.tmp/chatgpt-negatives"
rm -rf "${WORKDIR}"
mkdir -p "${WORKDIR}"

good="${ROOT}/plugins/chatgpt"
validate="${ROOT}/scripts/ci/chatgpt-validate.sh"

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
  if CHATGPT_PLUGIN_ROOT="${dest}" "${validate}" >"${WORKDIR}/${label}.out" 2>"${out}"; then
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

# 1) Fixed bearer / API key style headers must fail
dest="${WORKDIR}/fail-bearer"
clone_good "${dest}"
python3 - "${dest}/mcp.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
mcp = json.loads(p.read_text(encoding="utf-8"))
srv = mcp["mcpServers"]["dad-joke"]
srv["headers"] = {"Authorization": "Bearer fixed-api-key-not-allowed"}
# Also poison auth.type away from oauth to catch fixed-key packages that claim oauth incorrectly.
srv["extensions"]["com.openai"]["auth"]["type"] = "none"
p.write_text(json.dumps(mcp, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "bearer" "${dest}" "headers|auth\.type|oauth"

# 2) Missing privacy link must fail
dest="${WORKDIR}/fail-no-privacy"
clone_good "${dest}"
python3 - "${dest}/plugin.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
plugin = json.loads(p.read_text(encoding="utf-8"))
iface = plugin["extensions"]["com.openai"]["interface"]
iface.pop("privacyPolicyURL", None)
p.write_text(json.dumps(plugin, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "no-privacy" "${dest}" "privacyPolicyURL"

# 3) Wrong / non-hosted MCP URL must fail package validation
dest="${WORKDIR}/fail-bad-mcp-url"
clone_good "${dest}"
python3 - "${dest}/mcp.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
mcp = json.loads(p.read_text(encoding="utf-8"))
srv = mcp["mcpServers"]["dad-joke"]
srv["url"] = "https://example.com/not-dad-joke/mcp"
auth = srv["extensions"]["com.openai"]["auth"]
auth["authorizationUrl"] = "https://example.com/oauth/authorize"
auth["tokenUrl"] = "https://example.com/oauth/token"
auth["registrationUrl"] = "https://example.com/oauth/register"
auth["authorizationServerBase"] = "https://example.com"
auth["resource"] = "https://example.com/mcp"
p.write_text(json.dumps(mcp, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "bad-mcp-url" "${dest}" "exactly|mcp url|auth\."

# 4) Lookalike host must fail (substring host is not enough).
# Host is assembled at runtime so hygiene does not see a committed unexpected host.
dest="${WORKDIR}/fail-lookalike-host"
clone_good "${dest}"
python3 - "${dest}/mcp.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
mcp = json.loads(p.read_text(encoding="utf-8"))
# Lookalike: hosted hostname as a prefix of another registrable name.
evil = "https://" + "dj.barzoj.co" + ".evil.example.com"
srv = mcp["mcpServers"]["dad-joke"]
srv["url"] = evil + "/mcp"
auth = srv["extensions"]["com.openai"]["auth"]
auth["authorizationUrl"] = evil + "/oauth/authorize"
auth["tokenUrl"] = evil + "/oauth/token"
auth["registrationUrl"] = evil + "/oauth/register"
auth["authorizationServerBase"] = evil
auth["resource"] = evil + "/mcp"
p.write_text(json.dumps(mcp, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "lookalike-host" "${dest}" "exactly|dj\.barzoj\.co"

# 5) Escaping onboardingSkill path must fail
dest="${WORKDIR}/fail-escape-skill"
clone_good "${dest}"
python3 - "${dest}/plugin.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
plugin = json.loads(p.read_text(encoding="utf-8"))
plugin["extensions"]["com.openai"]["onboardingSkill"] = "../dad-joke/skills/dad-joke-parental-control/SKILL.md"
p.write_text(json.dumps(plugin, indent=2) + "\n", encoding="utf-8")
PY
expect_fail "escape-skill" "${dest}" "escapes package|package-relative"

echo "chatgpt-validate-negatives passed"
