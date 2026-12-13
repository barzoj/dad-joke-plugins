# Dad Joke ChatGPT plugin

Agent Plugins package for ChatGPT / Codex: remote MCP Streamable HTTP + OAuth (`auth.type = oauth`, Dynamic Client Registration) and the `dad-joke-parental-control` skill (same workflows as the Claude Code plugin).

Submission and domain verification for the hosted directory listing are done outside this repository.

## Package layout

| Path | Role |
| --- | --- |
| `plugin.json` | Agent Plugins manifest + OpenAI listing metadata |
| `mcp.json` | Remote MCP URL + `extensions.com.openai.auth` (OAuth DCR) |
| `skills/dad-joke-parental-control/` | Onboarding / workflow skill |
| `assets/` | Listing icons |

ZIP the contents of this directory (plugin root) when uploading to the OpenAI plugin directory.

## MCP endpoint

| Mode | Value |
| --- | --- |
| Hosted offer (default in `mcp.json`) | `https://dj.barzoj.co/mcp` |
| Self-host override | Edit `mcp.json`: set `url`, `authorizationUrl`, `tokenUrl`, `registrationUrl`, `authorizationServerBase`, and `resource` to your public origin (same origin as `DAD_JOKE_PUBLIC_BASE_URL` on the server). All must be HTTPS. |

## Auth

`extensions.com.openai.auth.type` is **`oauth`** with `client.mode` **`dcr`**. There is no fixed bearer token or API key in the package. Public remote MCP submissions must not use API-key or nonempty `headers` auth.

On first tool use, ChatGPT follows protected-resource / authorization-server metadata, registers a client, and completes authorization-code + PKCE with a parent account.

## Docs and privacy

- Product docs: https://github.com/barzoj/dad-joke
- Privacy: https://github.com/barzoj/dad-joke/blob/main/PRIVACY.md
- Safety / FAQ: linked from the core repo public pages

## Skill

Same parental-control workflows as `plugins/dad-joke/skills/dad-joke-parental-control/` (enroll → profiles → usage → evening game block), with the same safety rules.
