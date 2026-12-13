#!/usr/bin/env bash
# Drift/contract test: live MCP tools/list must cover every tool name and argument
# referenced by the plugin skill (and plugin docs). Supports a negative fixture mode.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

MODE="${1:-positive}" # positive | negative-fixture
BASE_URL="${DAD_JOKE_BASE_URL:-http://127.0.0.1:8080}"
PAT="${DAD_JOKE_PAT:-}"

need_cmd curl
need_cmd python3

if [[ -z "${PAT}" ]]; then
  echo "DAD_JOKE_PAT is required for contract-test" >&2
  exit 2
fi

refs_json="$(mktemp)"
raw_json="$(mktemp)"
cleanup() {
  rm -f "${refs_json}" "${raw_json}"
}
trap cleanup EXIT

if [[ "${MODE}" == "negative-fixture" ]]; then
  python3 "${ROOT}/scripts/ci/extract-tool-refs.py" "${ROOT}" \
    "${ROOT}/fixtures/contract-fail/SKILL.md" >"${refs_json}"
else
  python3 "${ROOT}/scripts/ci/extract-tool-refs.py" "${ROOT}" >"${refs_json}"
fi

HTTP_CODE=$(curl -sS -o "${raw_json}" -w '%{http_code}' -X POST "${BASE_URL%/}/mcp" \
  -H "Authorization: Bearer ${PAT}" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}')

if [[ "${HTTP_CODE}" != "200" ]]; then
  echo "tools/list HTTP ${HTTP_CODE}" >&2
  cat "${raw_json}" >&2 || true
  exit 1
fi

python3 - "${refs_json}" "${raw_json}" "${MODE}" <<'PY'
import json, sys

refs_path, raw_path, mode = sys.argv[1], sys.argv[2], sys.argv[3]
refs = json.load(open(refs_path, encoding="utf-8"))
raw = json.load(open(raw_path, encoding="utf-8"))
result = raw.get("result") or raw
tools = result.get("tools") or []
by_name = {}
for t in tools:
    name = t.get("name")
    if not name:
        continue
    schema = t.get("inputSchema") or t.get("input_schema") or {}
    props = schema.get("properties") or {}
    by_name[name] = set(props.keys())

missing_tools = [n for n in refs["tools"] if n not in by_name]
live_args = set()
for props in by_name.values():
    live_args |= props
missing_args = [a for a in refs["arguments"] if a not in live_args]

failed = bool(missing_tools or missing_args)

if mode == "negative-fixture":
    if not missing_tools:
        print("negative-fixture expected missing tools, but all referenced tools exist", file=sys.stderr)
        print("refs:", refs, file=sys.stderr)
        sys.exit(1)
    print("negative-fixture correctly detected missing tools:", ",".join(missing_tools))
    sys.exit(0)

if missing_tools:
    print("contract missing tools on server:", ",".join(missing_tools), file=sys.stderr)
if missing_args:
    print("contract missing arguments on server schemas:", ",".join(missing_args), file=sys.stderr)
if not refs["tools"]:
    print("extract-tool-refs found zero tools in skill/plugin; refusing empty contract", file=sys.stderr)
    sys.exit(1)

expected = {
    "assign_policy","get_job","get_machine","get_policy_status","get_usage",
    "list_events","list_facts","list_machines","manage_agent_tokens","manage_profile",
    "run_script","search_policy_catalog",
}
server_names = set(by_name)
if server_names != expected:
    print(f"server tool set drift: got={sorted(server_names)} want={sorted(expected)}", file=sys.stderr)
    failed = True

if failed:
    sys.exit(1)
print(
    f"contract-test passed (tools={len(by_name)} "
    f"refs_tools={len(refs['tools'])} refs_args={len(refs['arguments'])})"
)
PY
