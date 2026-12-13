#!/usr/bin/env bash
# Validate Cursor plugin package against pinned official schemas + derived MCP
# schema, plus semantic gates (MIT, hosted URL, no secrets, no AGPL vendoring).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

PKG="${CURSOR_PLUGIN_ROOT:-${ROOT}/plugins/cursor}"
SCHEMA_DIR="${ROOT}/schemas/cursor"
MARKETPLACE="${ROOT}/.cursor-plugin/marketplace.json"

need_cmd python3

python3 - <<'PY' "${PKG}" "${SCHEMA_DIR}" "${MARKETPLACE}" "${ROOT}"
import json, re, sys
from pathlib import Path
from urllib.parse import urlparse

try:
    import jsonschema
    from jsonschema import Draft7Validator
except ImportError as e:
    raise SystemExit(f"jsonschema required: {e}") from e

pkg = Path(sys.argv[1]).resolve()
schema_dir = Path(sys.argv[2])
marketplace_path = Path(sys.argv[3])
root = Path(sys.argv[4]).resolve()
errors: list[str] = []

HOSTED_ORIGIN = "https://dj.barzoj.co"
HOSTED_MCP = f"{HOSTED_ORIGIN}/mcp"

AGPL_MARKERS = (
    "GNU AFFERO GENERAL PUBLIC LICENSE",
    "GNU Affero General Public License",
    "AGPL-3.0",
    "AGPL-3.0-only",
    "AGPL-3.0-or-later",
)
SERVER_VENDOR_NAMES = {
    "go.mod",
    "go.sum",
    "main.go",
    "Dockerfile",
}
SERVER_VENDOR_DIRS = {"cmd", "internal", "pkg", "agent"}

TOKEN_LITERAL = re.compile(r"dj_(pat|agt|ses|oat|ort)_[0-9a-fA-F]{32,}")
HARDCODED_BEARER = re.compile(
    r"(?i)authorization[\"']?\s*[:=]\s*[\"']?\s*bearer\s+(?!\$\{)[A-Za-z0-9._\-]+"
)

def load(path: Path):
    with path.open(encoding="utf-8") as f:
        return json.load(f)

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

plugin_path = pkg / ".cursor-plugin" / "plugin.json"
mcp_path = pkg / "mcp.json"
if not plugin_path.is_file():
    raise SystemExit(f"missing {plugin_path}")
if not mcp_path.is_file():
    raise SystemExit(f"missing {mcp_path}")
if not marketplace_path.is_file():
    raise SystemExit(f"missing {marketplace_path}")

plugin = load(plugin_path)
mcp = load(mcp_path)
marketplace = load(marketplace_path)
plugin_schema = load(schema_dir / "plugin.schema.json")
marketplace_schema = load(schema_dir / "marketplace.schema.json")
mcp_schema = load(schema_dir / "mcp.schema.json")

# 1) Official Cursor plugin schema
try:
    Draft7Validator(plugin_schema).validate(plugin)
except jsonschema.ValidationError as e:
    errors.append(f"plugin.json schema: {e.message} at {list(e.path)}")

# 2) Official marketplace schema
try:
    Draft7Validator(marketplace_schema).validate(marketplace)
except jsonschema.ValidationError as e:
    errors.append(f"marketplace.json schema: {e.message} at {list(e.path)}")

# 3) Derived MCP schema
try:
    Draft7Validator(mcp_schema).validate(mcp)
except jsonschema.ValidationError as e:
    errors.append(f"mcp.json schema: {e.message} at {list(e.path)}")

# 4) License must be MIT (Marketplace forbids AGPL/copyleft in plugins)
lic = (plugin.get("license") or "").strip()
if lic != "MIT":
    errors.append(f"plugin license must be MIT, got {lic!r}")

# 5) Marketplace entry points at this package
plugins = marketplace.get("plugins") or []
if not isinstance(plugins, list) or not plugins:
    errors.append("marketplace.plugins must be a non-empty array")
else:
    entry = plugins[0]
    if entry.get("name") != "dad-joke":
        errors.append(f"marketplace plugin name want dad-joke, got {entry.get('name')!r}")
    src = entry.get("source") or ""
    want_src = "./plugins/cursor"
    if src != want_src:
        errors.append(f"marketplace plugin source want {want_src!r}, got {src!r}")
    if entry.get("name") != plugin.get("name"):
        errors.append("marketplace plugin name must match .cursor-plugin/plugin.json name")

# 6) MCP: exactly one HTTP server at hosted offer; OAuth primary (no fixed headers)
servers = mcp.get("mcpServers") or {}
if not isinstance(servers, dict) or len(servers) != 1:
    errors.append("mcp.json must declare exactly one mcpServers entry")
else:
    name, srv = next(iter(servers.items()))
    if not isinstance(srv, dict):
        errors.append(f"mcp server {name} must be an object")
    else:
        if srv.get("type") not in ("http", "streamable-http"):
            errors.append(f"mcp server type want http|streamable-http, got {srv.get('type')!r}")
        url = srv.get("url") or ""
        if not is_exact_https(url, HOSTED_MCP):
            errors.append(f"mcp url must be exactly {HOSTED_MCP!r}, got {url!r}")
        headers = srv.get("headers") or {}
        if headers:
            # Advanced PAT may use ${DAD_JOKE_PAT}; hardcoded secrets must fail.
            auth = headers.get("Authorization") or headers.get("authorization") or ""
            if auth and "DAD_JOKE_PAT" not in auth and "${" not in auth:
                errors.append(
                    "hardcoded Authorization token in mcp.json is forbidden; use ${DAD_JOKE_PAT} or omit headers for OAuth"
                )
            if TOKEN_LITERAL.search(json.dumps(headers)):
                errors.append("mcp.json headers contain a live token literal")
            # Default package must stay OAuth-primary (no headers committed).
            errors.append(
                "committed mcp.json must omit headers so OAuth stays primary; Advanced PAT is documented + env-driven"
            )

# 7) Optional Advanced variable (when declared) must be DAD_JOKE_PAT and not required
variables = plugin.get("variables")
if variables is not None:
    if not isinstance(variables, dict) or variables.get("type") != "object":
        errors.append("variables must be a JSON Schema object with type=object")
    else:
        props = variables.get("properties") or {}
        if "DAD_JOKE_PAT" not in props:
            errors.append("variables.properties must declare DAD_JOKE_PAT for Advanced auth")
        required = variables.get("required") or []
        if "DAD_JOKE_PAT" in required:
            errors.append("DAD_JOKE_PAT must not be required (OAuth is primary)")

# 8) Skill + rule exist
skill = pkg / "skills" / "dad-joke-parental-control" / "SKILL.md"
if not skill.is_file():
    errors.append("missing skills/dad-joke-parental-control/SKILL.md")
rule = pkg / "rules" / "dad-joke-parental-control.mdc"
if not rule.is_file():
    errors.append("missing rules/dad-joke-parental-control.mdc")

# 9) No AGPL / vendored server code under the plugin directory
for path in pkg.rglob("*"):
    if not path.is_file():
        # Directory name markers
        if path.name in SERVER_VENDOR_DIRS and path.is_dir():
            # Only flag if it looks like Go layout with sources
            if any(path.rglob("*.go")):
                errors.append(f"vendored server directory not allowed: {path.relative_to(pkg)}")
        continue
    rel = path.relative_to(pkg)
    if path.name in SERVER_VENDOR_NAMES:
        errors.append(f"vendored server file not allowed: {rel}")
        continue
    if path.suffix.lower() in {".go", ".exe", ".dll"}:
        errors.append(f"vendored binary/source not allowed: {rel}")
        continue
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        continue
    for marker in AGPL_MARKERS:
        if marker in text:
            errors.append(f"AGPL marker in plugin package {rel}: {marker}")
            break
    if TOKEN_LITERAL.search(text):
        errors.append(f"live token literal in plugin package {rel}")
    if path.name == "mcp.json" and HARDCODED_BEARER.search(text):
        errors.append(f"hardcoded bearer token in {rel}")

# 10) mcpServers path in manifest resolves inside package
mcp_ref = plugin.get("mcpServers")
if isinstance(mcp_ref, str):
    if mcp_ref != "./mcp.json":
        errors.append(f"mcpServers path want ./mcp.json, got {mcp_ref!r}")
    resolved = (pkg / mcp_ref).resolve()
    try:
        resolved.relative_to(pkg)
    except ValueError:
        errors.append(f"mcpServers path escapes package: {mcp_ref}")

if errors:
    for e in errors:
        print(e, file=sys.stderr)
    sys.exit(1)
print(f"cursor-validate passed ({pkg})")
PY
