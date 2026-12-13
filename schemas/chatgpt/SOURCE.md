# ChatGPT / Agent Plugins schemas (pinned)

| File | Role | Upstream |
| --- | --- | --- |
| `plugin.schema.json` | Official Agent Plugins 1.0.0 plugin manifest | https://agent-plugins.org/schemas/1.0.0/plugin.schema.json |
| `mcp.schema.json` | Official Agent Plugins 1.0.0 MCP config | https://agent-plugins.org/schemas/1.0.0/mcp.schema.json |
| `openai-mcp-auth.schema.json` | **Derived** OpenAI `extensions.com.openai.auth` object | https://developers.openai.com/plugins/deploy/submission · https://developers.openai.com/plugins/build/auth · https://developers.openai.com/plugins/build/plugins |

## Why a derived auth schema?

The published Agent Plugins `mcp.schema.json` closes each remote server object (`additionalProperties: false`) and does **not** model `extensions`. OpenAI’s submission and packaging docs require `extensions["com.openai"].auth` on remote MCP entries (`type`, `authorizationUrl`, `tokenUrl`, `client.mode`, plus `registrationUrl` for `dcr`).

CI therefore:

1. Validates `plugin.json` against the pinned official plugin schema.
2. Validates the MCP transport shape (`type`, `url`, optional `headers`) against the pinned official MCP schema with `extensions` stripped for that check only.
3. Validates `extensions.com.openai.auth` against `openai-mcp-auth.schema.json` (this derived schema).
4. Applies semantic gates (OAuth-only, no fixed bearer/API key headers, privacy URL present, hosted MCP/OAuth HTTPS hosts).

Bump the pinned official JSON files intentionally when Agent Plugins publishes a newer schema that includes OpenAI auth extensions.
