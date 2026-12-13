# Dad Joke Cursor plugin

Thin MIT Cursor plugin: remote MCP Streamable HTTP to Dad Joke plus the `dad-joke-parental-control` skill (and optional rule) reused from the Claude package. **No AGPL server code is vendored** — Marketplace publisher terms disallow copyleft licenses in plugins.

Marketplace / cursor.directory submission is handled outside this repository.

## Package layout

| Path | Role |
| --- | --- |
| `.cursor-plugin/plugin.json` | Cursor plugin manifest (`license: MIT`) |
| `mcp.json` | Remote MCP URL (hosted default; OAuth primary) |
| `skills/dad-joke-parental-control/` | Parental-control Agent Skill |
| `rules/dad-joke-parental-control.mdc` | Same workflow as a Cursor rule |

Repo marketplace index: [`.cursor-plugin/marketplace.json`](../../.cursor-plugin/marketplace.json).

## MCP endpoint

| Mode | Value |
| --- | --- |
| Hosted offer (default in `mcp.json`) | `https://dj.barzoj.co/mcp` |
| Self-host override | Edit `mcp.json` `url` to your public HTTPS `/mcp` origin (same origin as `DAD_JOKE_PUBLIC_BASE_URL` on the server). |

## Auth

1. **OAuth (preferred)** — leave Advanced unset. On first tool use the client follows the `401` `WWW-Authenticate` / protected-resource metadata challenge, opens browser login/consent, and stores tokens.
2. **Advanced PAT** — only when the client cannot do OAuth. Create a `dj_pat_…` on `/account/tokens`, set env / plugin variable `DAD_JOKE_PAT`, and configure a bearer header (never paste secrets into chat):

```json
{
  "mcpServers": {
    "dad-joke": {
      "type": "http",
      "url": "https://dj.barzoj.co/mcp",
      "headers": {
        "Authorization": "Bearer ${DAD_JOKE_PAT}"
      }
    }
  }
}
```

The committed `mcp.json` intentionally omits headers so OAuth stays primary and no secrets land in the package.

## Docs and product

- Product (AGPL): https://github.com/barzoj/dad-joke
- Privacy: https://github.com/barzoj/dad-joke/blob/main/PRIVACY.md
- Architecture / MCP contracts: core repo `docs/ARCHITECTURE.md`

## Skill / rule

Same parental-control workflows as `plugins/dad-joke/skills/dad-joke-parental-control/` (enroll → profiles → usage → evening game block), with the same safety rules.
