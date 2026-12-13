#!/usr/bin/env python3
"""Extract MCP tool names and argument keys referenced by the plugin skill and configs."""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

KNOWN_TOOLS = {
    "assign_policy",
    "get_job",
    "get_machine",
    "get_policy_status",
    "get_usage",
    "list_events",
    "list_facts",
    "list_machines",
    "manage_agent_tokens",
    "manage_profile",
    "run_script",
    "search_policy_catalog",
}

TOOL_PREFIXES = (
    "list_",
    "get_",
    "manage_",
    "run_",
    "search_",
    "assign_",
)

# Top-level MCP inputSchema property names we care about when mentioned in docs.
KNOWN_ARGS = {
    "action",
    "cursor",
    "date",
    "expected_version",
    "expires_at",
    "from",
    "id",
    "job_id",
    "kind",
    "limit",
    "machine_id",
    "name",
    "overrides",
    "payload",
    "preview",
    "profile_ids",
    "q",
    "timeout_seconds",
    "to",
    "type",
    "vars",
}

IGNORE_AS_ARGS = {
    "dj_pat_",
    "dj_agt_",
    "dj_ses_",
    "dj_oat_",
    "dj_ort_",
    "child_sid",
    "exe_sha256",
    "yyyy_mm_dd",
}

TOKEN = re.compile(r"`([A-Za-z][A-Za-z0-9_]{0,60})`")


def looks_like_tool(name: str) -> bool:
    if name in KNOWN_TOOLS:
        return True
    if name.endswith("_policy"):
        return True
    return any(name.startswith(p) for p in TOOL_PREFIXES)


def extract_from_text(text: str) -> tuple[set[str], set[str]]:
    tools: set[str] = set()
    args: set[str] = set()
    for m in TOKEN.finditer(text):
        name = m.group(1)
        low = name.lower()
        if looks_like_tool(low):
            tools.add(low)
            continue
        if low in IGNORE_AS_ARGS or low.startswith("dj_"):
            continue
        if low in KNOWN_ARGS:
            args.add(low)
    return tools, args


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    skill_paths = list((root / "plugins").rglob("SKILL.md"))
    if len(sys.argv) > 2:
        skill_paths = [Path(p) for p in sys.argv[2:]]

    tools: set[str] = set()
    args: set[str] = set()
    for path in skill_paths:
        text = path.read_text(encoding="utf-8")
        t, a = extract_from_text(text)
        tools |= t
        args |= a

    if len(sys.argv) <= 2:
        plugins_root = root / "plugins"
        if plugins_root.is_dir():
            for path in plugins_root.rglob("*"):
                if not path.is_file():
                    continue
                if path.suffix.lower() not in {".md", ".mdc", ".json"}:
                    continue
                if path.name == "SKILL.md":
                    continue
                text = path.read_text(encoding="utf-8")
                t, a = extract_from_text(text)
                tools |= t
                args |= a

    json.dump({"tools": sorted(tools), "arguments": sorted(args)}, sys.stdout, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
