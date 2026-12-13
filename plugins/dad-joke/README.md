# Dad Joke Claude Code plugin

Packages a remote MCP connection to Dad Joke plus the `dad-joke-parental-control` Agent Skill.

Install from this marketplace (Claude Code 2.1.275+):

```text
/plugin install dad-joke --marketplace barzoj/dad-joke-plugins
```

Or from the shell:

```bash
claude plugin marketplace add barzoj/dad-joke-plugins
claude plugin install dad-joke@dad-joke-plugins
```

## MCP endpoint

Default (hosted offer): `https://dj.barzoj.co/mcp` (Streamable HTTP).

Override for any other deployment:

```bash
export DAD_JOKE_MCP_URL='https://mcp.example.com/mcp'
```

The plugin expands `${DAD_JOKE_MCP_URL:-https://dj.barzoj.co/mcp}` in `.mcp.json`.

## Auth

1. **OAuth (preferred)** — leave Advanced unset. On first use the client follows the `401` `WWW-Authenticate` challenge, opens browser login/consent, and stores tokens.
2. **Advanced PAT** — only when the client cannot do OAuth. Create a `dj_pat_…` on `/account/tokens`, then configure a bearer header from the environment (never paste secrets into chat):

```json
{
  "mcpServers": {
    "dad-joke": {
      "type": "http",
      "url": "${DAD_JOKE_MCP_URL:-https://dj.barzoj.co/mcp}",
      "headers": {
        "Authorization": "Bearer ${DAD_JOKE_PAT}"
      }
    }
  }
}
```

```bash
export DAD_JOKE_PAT='dj_pat_…'
```

## Skill

`skills/dad-joke-parental-control/` steers enroll → profiles → usage → scheduled game block, with safety rules (confirm before policy changes; never weaken restrictions on the child's request; no secrets in chat).
