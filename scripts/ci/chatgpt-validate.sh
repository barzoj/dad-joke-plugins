#!/usr/bin/env bash
# Validate ChatGPT Agent Plugins package against pinned official schemas +
# derived OpenAI auth schema, plus semantic gates (OAuth-only, privacy URL, hosts).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

PKG="${CHATGPT_PLUGIN_ROOT:-${ROOT}/plugins/chatgpt}"
SCHEMA_DIR="${ROOT}/schemas/chatgpt"

need_cmd python3

python3 - <<'PY' "${PKG}" "${SCHEMA_DIR}"
import json, sys
from pathlib import Path
from urllib.parse import urlparse

try:
    import jsonschema
    from jsonschema import Draft202012Validator
except ImportError as e:
    raise SystemExit(f"jsonschema required: {e}") from e

pkg = Path(sys.argv[1]).resolve()
schema_dir = Path(sys.argv[2])
errors: list[str] = []

HOSTED_ORIGIN = "https://dj.barzoj.co"
HOSTED_MCP = f"{HOSTED_ORIGIN}/mcp"
EXPECTED_AUTH = {
    "authorizationUrl": f"{HOSTED_ORIGIN}/oauth/authorize",
    "tokenUrl": f"{HOSTED_ORIGIN}/oauth/token",
    "registrationUrl": f"{HOSTED_ORIGIN}/oauth/register",
    "authorizationServerBase": HOSTED_ORIGIN,
    "resource": HOSTED_MCP,
}
EXPECTED_PRIVACY = "https://github.com/barzoj/dad-joke/blob/main/PRIVACY.md"

def load(path: Path):
    with path.open(encoding="utf-8") as f:
        return json.load(f)

def inside_pkg(path: Path) -> bool:
    try:
        path.resolve().relative_to(pkg)
        return True
    except ValueError:
        return False

def is_exact_https(url: str, want: str) -> bool:
    if url != want:
        return False
    u = urlparse(url)
    return (
        u.scheme == "https"
        and u.hostname == "dj.barzoj.co"
        and u.username is None
        and u.password is None
        and u.query == ""
        and u.fragment == ""
    )

plugin_path = pkg / "plugin.json"
mcp_path = pkg / "mcp.json"
if not plugin_path.is_file():
    raise SystemExit(f"missing {plugin_path}")
if not mcp_path.is_file():
    raise SystemExit(f"missing {mcp_path}")

plugin = load(plugin_path)
mcp = load(mcp_path)
plugin_schema = load(schema_dir / "plugin.schema.json")
mcp_schema = load(schema_dir / "mcp.schema.json")
auth_schema = load(schema_dir / "openai-mcp-auth.schema.json")

# 1) Official plugin schema
try:
    Draft202012Validator(plugin_schema).validate(plugin)
except jsonschema.ValidationError as e:
    errors.append(f"plugin.json schema: {e.message} at {list(e.path)}")

# 2) Official MCP schema with extensions stripped (official schema closes servers)
mcp_transport = json.loads(json.dumps(mcp))
for name, srv in list((mcp_transport.get("mcpServers") or {}).items()):
    if isinstance(srv, dict) and "extensions" in srv:
        srv = dict(srv)
        srv.pop("extensions", None)
        mcp_transport["mcpServers"][name] = srv
try:
    Draft202012Validator(mcp_schema).validate(mcp_transport)
except jsonschema.ValidationError as e:
    errors.append(f"mcp.json transport schema: {e.message} at {list(e.path)}")

# 3) Derived OpenAI auth schema
servers = mcp.get("mcpServers") or {}
if not isinstance(servers, dict) or len(servers) != 1:
    errors.append("mcp.json must declare exactly one mcpServers entry")
else:
    name, srv = next(iter(servers.items()))
    if not isinstance(srv, dict):
        errors.append(f"mcp server {name} must be an object")
    else:
        headers = srv.get("headers")
        if headers:
            errors.append("public ChatGPT MCP entry must not set nonempty headers (no fixed bearer/API key)")
        auth = (
            ((srv.get("extensions") or {}).get("com.openai") or {}).get("auth")
        )
        if not isinstance(auth, dict):
            errors.append("mcp.json missing extensions.com.openai.auth")
        else:
            try:
                Draft202012Validator(auth_schema).validate(auth)
            except jsonschema.ValidationError as e:
                errors.append(f"openai auth schema: {e.message} at {list(e.path)}")
            if auth.get("type") != "oauth":
                errors.append(f"auth.type must be oauth, got {auth.get('type')!r}")
            client = auth.get("client") or {}
            if client.get("mode") != "dcr":
                errors.append(f"client.mode must be dcr for Dad Joke, got {client.get('mode')!r}")
            for key, want in EXPECTED_AUTH.items():
                val = auth.get(key) or ""
                if not is_exact_https(val, want):
                    errors.append(
                        f"auth.{key} must be exactly {want!r} (https, host dj.barzoj.co, no userinfo); got {val!r}"
                    )
            url = srv.get("url") or ""
            if not is_exact_https(url, HOSTED_MCP):
                errors.append(f"mcp url must be exactly {HOSTED_MCP!r}, got {url!r}")

# 4) Privacy + docs links in OpenAI interface
iface = ((plugin.get("extensions") or {}).get("com.openai") or {}).get("interface") or {}
privacy = iface.get("privacyPolicyURL") or ""
if privacy != EXPECTED_PRIVACY:
    errors.append(
        f"extensions.com.openai.interface.privacyPolicyURL must be exactly {EXPECTED_PRIVACY!r}, got {privacy!r}"
    )
for key in ("websiteURL", "supportURL", "termsOfServiceURL"):
    if not iface.get(key):
        errors.append(f"extensions.com.openai.interface.{key} required")

# 5) Referenced assets + skill exist and stay inside the package root
for rel in (iface.get("logo"), iface.get("composerIcon")):
    if not rel:
        continue
    if not isinstance(rel, str) or not rel.startswith("./"):
        errors.append(f"asset path must be package-relative ./…, got {rel!r}")
        continue
    p = (pkg / rel).resolve()
    if not inside_pkg(p):
        errors.append(f"asset path escapes package: {rel}")
    elif not p.is_file():
        errors.append(f"missing asset {rel}")
onboarding = ((plugin.get("extensions") or {}).get("com.openai") or {}).get("onboardingSkill")
if onboarding:
    if not isinstance(onboarding, str) or not onboarding.startswith("./"):
        errors.append(f"onboardingSkill must be package-relative ./…, got {onboarding!r}")
    else:
        sp = (pkg / onboarding).resolve()
        if not inside_pkg(sp):
            errors.append(f"onboardingSkill escapes package: {onboarding}")
        elif not sp.is_file():
            errors.append(f"missing onboardingSkill {onboarding}")
skill = pkg / "skills" / "dad-joke-parental-control" / "SKILL.md"
if not skill.is_file():
    errors.append("missing skills/dad-joke-parental-control/SKILL.md")

if errors:
    for e in errors:
        print(e, file=sys.stderr)
    sys.exit(1)
print(f"chatgpt-validate passed ({pkg})")
PY
