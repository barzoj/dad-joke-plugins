# Dad Joke plugins

MIT-licensed Claude Code marketplace and plugin for [Dad Joke](https://github.com/barzoj/dad-joke) parental control.

This repository does **not** vendor the AGPL server. It ships:

- A Claude Code **marketplace** (`.claude-plugin/marketplace.json`)
- Plugin `dad-joke` with remote MCP config + Agent Skill `dad-joke-parental-control`

Core product docs and MCP contracts live in `barzoj/dad-joke` (`README.md`, `AGENTS.md`, `docs/ARCHITECTURE.md`).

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

## MCP URL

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
2. **Advanced PAT** — set `DAD_JOKE_PAT` to a `dj_pat_…` created on `/account/tokens` and configure the MCP `Authorization: Bearer ${DAD_JOKE_PAT}` header (see `plugins/dad-joke/README.md`). Never commit or paste tokens into chat.

## Skill coverage

The Agent Skill walks parents through:

- Enrolling a Windows PC (`manage_agent_tokens` → install with `dj_agt_…` → `list_machines`)
- Assigning builtin profiles (`manage_profile`, `assign_policy`, `get_policy_status`)
- Checking usage (`get_usage`, `list_facts`)
- Scheduled evening game block (`builtin:games_evening` via `assign_policy`)

Safety notes in the skill: confirm before policy changes; never weaken the child's restrictions on the child's request; no secrets in chat.

## CI

GitHub Actions (GitHub-hosted `ubuntu-latest`) is the E2E harness for this repo: Claude plugin validate (pinned CLI), JSON lint, hygiene/secrets scan, live contract + auth-path tests against `barzoj/dad-joke` at a pinned commit. See `AGENTS.md` and `.github/workflows/ci.yml`.

## License

[MIT](LICENSE)
