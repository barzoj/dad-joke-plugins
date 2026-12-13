# Dad Joke plugins

MIT-licensed assistant packages for [Dad Joke](https://github.com/barzoj/dad-joke) parental control.

This repository does **not** vendor the AGPL server. It ships:

- A Claude Code **marketplace** (`.claude-plugin/marketplace.json`)
- Claude plugin `dad-joke` with remote MCP config + Agent Skill `dad-joke-parental-control`
- A ChatGPT / Codex **Agent Plugins** package (`plugins/chatgpt/`) with remote MCP Streamable HTTP + OAuth DCR and the same skill
- A Cursor plugin (`plugins/cursor/`) with `.cursor-plugin/plugin.json` + `mcp.json` pointing at the remote MCP (OAuth primary; Advanced PAT via env), plus the same skill/rule

Core product docs and MCP contracts live in `barzoj/dad-joke` (`README.md`, `AGENTS.md`, `docs/ARCHITECTURE.md`, `PRIVACY.md`).

## Install (Claude Code)

```bash
claude plugin marketplace add barzoj/dad-joke-plugins
claude plugin install dad-joke@dad-joke-plugins
```

Or from a local checkout:

```bash
claude plugin marketplace add ./dad-joke-plugins
claude plugin install dad-joke@dad-joke-plugins
```

Validate without installing:

```bash
claude plugin validate .
claude plugin validate ./plugins/dad-joke
```

## ChatGPT plugin

Package root: [`plugins/chatgpt/`](plugins/chatgpt/). Point the OpenAI plugin ZIP at that directory’s contents (`plugin.json`, `mcp.json`, `skills/`, `assets/`).

| Item | Value |
| --- | --- |
| MCP (hosted default) | `https://dj.barzoj.co/mcp` (Streamable HTTP) |
| Auth | `extensions.com.openai.auth.type = oauth`, `client.mode = dcr` (no fixed bearer/API key) |
| Privacy | https://github.com/barzoj/dad-joke/blob/main/PRIVACY.md |
| Docs | https://github.com/barzoj/dad-joke |

Self-hosters: edit `plugins/chatgpt/mcp.json` so `url` and the OAuth URLs (`authorizationUrl`, `tokenUrl`, `registrationUrl`, `authorizationServerBase`, `resource`) use your public HTTPS origin (the same origin as `DAD_JOKE_PUBLIC_BASE_URL` on the server).

Directory submission and domain verification for the hosted listing are handled outside this repository. Details: [`plugins/chatgpt/README.md`](plugins/chatgpt/README.md).

## Cursor plugin

Package root: [`plugins/cursor/`](plugins/cursor/). Cursor marketplace index: [`.cursor-plugin/marketplace.json`](.cursor-plugin/marketplace.json).

| Item | Value |
| --- | --- |
| MCP (hosted default) | `https://dj.barzoj.co/mcp` |
| Auth | OAuth (primary); Advanced PAT via env / `${DAD_JOKE_PAT}` header (documented; not committed) |
| License | MIT (no AGPL server code in the plugin) |
| Docs | https://github.com/barzoj/dad-joke |

Self-hosters: edit `plugins/cursor/mcp.json` `url` to your public HTTPS `/mcp` origin. Marketplace submission is out of scope for this repository. Details: [`plugins/cursor/README.md`](plugins/cursor/README.md).

## MCP URL (Claude)

| Mode | URL |
| --- | --- |
| Hosted offer (default) | `https://dj.barzoj.co/mcp` |
| Override | set `DAD_JOKE_MCP_URL` to your Streamable HTTP `/mcp` URL |

Example override:

```bash
export DAD_JOKE_MCP_URL='https://mcp.example.com/mcp'
```

## Auth

1. **OAuth (preferred)** — complete browser login/consent when the client challenges after a `401` with `WWW-Authenticate` / protected-resource metadata.
2. **Advanced PAT** (Claude / Cursor / generic clients) — set `DAD_JOKE_PAT` to a `dj_pat_…` created on `/account/tokens` and configure the MCP `Authorization: Bearer ${DAD_JOKE_PAT}` header (see `plugins/dad-joke/README.md` and `plugins/cursor/README.md`). Never commit or paste tokens into chat. The ChatGPT public package does not ship a PAT header path.

## Skill coverage

The Agent Skill walks parents through:

- Enrolling a Windows PC (`manage_agent_tokens` → install with `dj_agt_…` → `list_machines`)
- Assigning builtin profiles (`manage_profile`, `assign_policy`, `get_policy_status`)
- Checking usage (`get_usage`, `list_facts`)
- Scheduled evening game block (`builtin:games_evening` via `assign_policy`)

Safety notes in the skill: confirm before policy changes; never weaken the child's restrictions on the child's request; no secrets in chat.

## CI

GitHub Actions (GitHub-hosted `ubuntu-latest`) is the E2E harness for this repo: Claude plugin validate (pinned CLI), ChatGPT schema + OAuth E2E, Cursor schema + OAuth E2E, JSON lint, hygiene/secrets scan, live contract + auth-path tests against `barzoj/dad-joke` at a pinned commit. See `AGENTS.md` and `.github/workflows/ci.yml`.

## License

[MIT](LICENSE)
