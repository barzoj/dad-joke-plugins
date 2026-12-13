# AGENTS.md

Guidance for coding and review agents working in **barzoj/dad-joke-plugins** (MIT). The AGPL control plane and Windows agent live in [barzoj/dad-joke](https://github.com/barzoj/dad-joke) — read that repo’s `README.md`, `AGENTS.md`, and `docs/ARCHITECTURE.md` for real MCP tool names, arguments, and safety semantics. **Do not vendor or copy server code into this repository.**

## Engineering rules

| Rule | Expectation |
| --- | --- |
| **E2E-first / testing spec** | The GitHub Actions workflow on GitHub-hosted `ubuntu-latest` is the acceptance bar and the most important artifact. Cover happy path, negatives, and edge cases in the same PR. Reviewers reject PRs without the harness below. |
| **KISS** | Simplest direct packaging; no speculative abstractions or duplicate product logic. |
| **Docs describe current design only** | README / skill / AGENTS describe what exists now. No roadmaps or temporary version-scope lists. |
| **No server vendoring** | Reference remote MCP only. Pin `barzoj/dad-joke` commits in CI; never copy `cmd/server` or agent sources here. |
| **Public-repo hygiene** | No hosts/IPs other than the hosted-offer link `https://dj.barzoj.co` (loopback only inside CI harness scripts). No infra repo names, cloud provider names, secrets/tokens, or the forbidden personal tokens scanned by `scripts/ci/hygiene-scan.sh`. Nothing instance-specific beyond the hosted-offer default URL. |
| **Runners** | Do not change GitHub Actions `runs-on`, add a runner group, or add any runner label. New workflows use standard `ubuntu-latest` only. |
| **Out of scope** | Rate limiting and similar hardening are never bundled into feature tickets here. |

## Mandatory CI harness

Every PR must keep these green:

1. **`claude plugin validate`** (Claude Code CLI version pinned in `versions.env`) on the marketplace root and `plugins/dad-joke`.
2. **JSON schema/lint** for marketplace, plugin manifest, and `.mcp.json`.
3. **ChatGPT package validate** — `plugins/chatgpt` against pinned Agent Plugins schemas plus derived OpenAI auth schema (`schemas/chatgpt/`); negatives for fixed bearer/API key, missing privacy URL, and wrong MCP/OAuth hosts must fail.
4. **ChatGPT OAuth E2E** — against the locally built dad-joke server: protected-resource + authorization-server metadata from the manifest discovery path resolve; DCR + authorization-code + PKCE complete with a test parent; issued token lists MCP tools; skill/tool descriptions match the live server; unreachable/broken metadata fails closed.
5. **Cursor package validate** — `plugins/cursor` against pinned official Cursor plugin/marketplace schemas (`schemas/cursor/` from `cursor/plugins`) plus derived MCP schema; negatives for hardcoded token in `mcp.json`, non-MIT license, vendored AGPL/server files, and broken MCP URL must fail.
6. **Cursor OAuth E2E** — against the locally built dad-joke server: OAuth metadata discovery from the MCP origin; DCR + authorization-code + PKCE (same harness pattern as ChatGPT); tools/list covers Cursor skill/rule refs; unreachable/broken metadata fails closed.
7. **Drift/contract test** — build dad-joke from `https://github.com/barzoj/dad-joke` at the pinned commit, start it locally, `tools/list`, assert every tool name and argument the skill/plugin reference exists. A fixture skill that references a non-existent tool must fail this check.
8. **Auth-path test** against that local server — unauthenticated → `401` with `WWW-Authenticate` pointing at OAuth metadata; valid PAT via the documented Advanced header env works; bad PAT rejected.
9. **Hygiene / secrets scan** — token-pattern and forbidden-content scan fails the build on leaks; self-test proves a planted token pattern fails.

If `claude plugin marketplace add` cannot run non-interactively in CI, document that in the PR and keep validate + JSON checks as the installability gate (see `scripts/ci/marketplace-install-smoke.sh`).

## Code review checklist

- [ ] No AGPL server/agent source vendored.
- [ ] Skill/MCP references match live tool contracts (CI contract test).
- [ ] OAuth remains primary; Advanced PAT is env-header only; no secrets in docs or chat examples.
- [ ] ChatGPT package declares `auth.type = oauth` (DCR) with no fixed bearer/API key; privacy + docs links present.
- [ ] Cursor plugin `license` is MIT; committed `mcp.json` has no headers/secrets; Advanced PAT documented via `${DAD_JOKE_PAT}`.
- [ ] Self-hosters can override the MCP URL (Claude: `DAD_JOKE_MCP_URL`; ChatGPT/Cursor: edit package `mcp.json` HTTPS URLs).
- [ ] Hygiene scan clean; no forbidden wording or unexpected hosts.
- [ ] `runs-on` remains plain `ubuntu-latest` with no runner group/label changes.
- [ ] Docs/skill updated in the same PR when user-visible install or auth steps change.
