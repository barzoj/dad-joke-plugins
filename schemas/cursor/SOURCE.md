# Cursor plugin schemas (pinned)

| File | Role | Upstream |
| --- | --- | --- |
| `plugin.schema.json` | Official Cursor `.cursor-plugin/plugin.json` | https://github.com/cursor/plugins/blob/67f6abcbeaa4b549c30f7fd7074424b3f747dcab/schemas/plugin.schema.json |
| `marketplace.schema.json` | Official Cursor `.cursor-plugin/marketplace.json` | https://github.com/cursor/plugins/blob/67f6abcbeaa4b549c30f7fd7074424b3f747dcab/schemas/marketplace.schema.json |
| `mcp.schema.json` | **Derived** Cursor plugin `mcp.json` (HTTP remote MCP) | https://cursor.com/docs/plugins.md · https://cursor.com/docs/reference/plugins · official examples under https://github.com/cursor/plugins (`type: http` + `url`, optional `headers` with `${VAR}`) |

Pinned commit: see `CURSOR_PLUGINS_SCHEMA_COMMIT` in `versions.env`.

## Why a derived MCP schema?

`cursor/plugins` publishes official JSON Schema for the plugin and marketplace manifests only. There is no separate published `mcp.schema.json` in that repository. Cursor docs and first-party plugins define remote MCP entries as:

```json
{
  "mcpServers": {
    "example": {
      "type": "http",
      "url": "https://example.com/mcp"
    }
  }
}
```

Optional Advanced bearer auth uses `headers.Authorization` with a `${VAR}` placeholder declared in the plugin `variables` schema (never a hardcoded secret). CI therefore:

1. Validates `.cursor-plugin/plugin.json` against the pinned official plugin schema.
2. Validates repo `.cursor-plugin/marketplace.json` against the pinned official marketplace schema.
3. Validates `mcp.json` against `mcp.schema.json` (this derived schema).
4. Applies semantic gates (MIT license, hosted MCP HTTPS host, no hardcoded tokens, no AGPL/server vendoring under the plugin dir).

Bump the pinned official JSON files intentionally when `cursor/plugins` publishes a newer schema commit.
