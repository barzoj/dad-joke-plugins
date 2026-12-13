#!/usr/bin/env bash
# JSON syntax + lightweight schema checks for marketplace/plugin manifests and MCP config.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "${ROOT}"

need() { command -v "$1" >/dev/null || { echo "missing $1" >&2; exit 2; }; }
need python3

python3 - <<'PY'
import json, sys
from pathlib import Path

root = Path(".")
errors = []

def load(path: Path):
    try:
        with path.open(encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:
        errors.append(f"{path}: invalid JSON: {e}")
        return None

marketplace = load(root / ".claude-plugin" / "marketplace.json")
plugin = load(root / "plugins" / "dad-joke" / ".claude-plugin" / "plugin.json")
mcp = load(root / "plugins" / "dad-joke" / ".mcp.json")

if marketplace is not None:
    for key in ("name", "owner", "plugins"):
        if key not in marketplace:
            errors.append(f"marketplace.json missing {key}")
    if marketplace.get("name") != "dad-joke-plugins":
        errors.append(f"marketplace name want dad-joke-plugins, got {marketplace.get('name')}")
    owner = marketplace.get("owner") or {}
    if not isinstance(owner, dict) or not owner.get("name"):
        errors.append("marketplace.owner.name required")
    plugins = marketplace.get("plugins")
    if not isinstance(plugins, list) or not plugins:
        errors.append("marketplace.plugins must be a non-empty array")
    else:
        entry = plugins[0]
        if entry.get("name") != "dad-joke":
            errors.append(f"plugin entry name want dad-joke, got {entry.get('name')}")
        if entry.get("source") != "./plugins/dad-joke":
            errors.append(f"plugin entry source want ./plugins/dad-joke, got {entry.get('source')}")

if plugin is not None:
    for key in ("name", "description"):
        if key not in plugin:
            errors.append(f"plugin.json missing {key}")
    if plugin.get("name") != "dad-joke":
        errors.append(f"plugin.json name want dad-joke, got {plugin.get('name')}")

if mcp is not None:
    servers = mcp.get("mcpServers")
    if not isinstance(servers, dict) or "dad-joke" not in servers:
        errors.append(".mcp.json must declare mcpServers.dad-joke")
    else:
        srv = servers["dad-joke"]
        if srv.get("type") not in ("http", "streamable-http"):
            errors.append(f"mcp server type want http|streamable-http, got {srv.get('type')}")
        url = srv.get("url") or ""
        if "dj.barzoj.co/mcp" not in url and "DAD_JOKE_MCP_URL" not in url:
            errors.append("mcp server url must default to hosted offer or DAD_JOKE_MCP_URL override")
        headers = srv.get("headers") or {}
        auth = headers.get("Authorization") or headers.get("authorization") or ""
        # Advanced PAT path must be env-driven when present; OAuth-only (no header) is also OK.
        if auth and "DAD_JOKE_PAT" not in auth:
            errors.append("Authorization header must reference DAD_JOKE_PAT env for Advanced path")

skill = root / "plugins" / "dad-joke" / "skills" / "dad-joke-parental-control" / "SKILL.md"
if not skill.is_file():
    errors.append("missing plugins/dad-joke/skills/dad-joke-parental-control/SKILL.md")
else:
    text = skill.read_text(encoding="utf-8")
    if not text.startswith("---"):
        errors.append("SKILL.md must start with YAML frontmatter")
    if "name: dad-joke-parental-control" not in text.split("---", 2)[1]:
        errors.append("SKILL.md frontmatter name must be dad-joke-parental-control")

if errors:
    for e in errors:
        print(e, file=sys.stderr)
    sys.exit(1)
print("validate-json passed")
PY
