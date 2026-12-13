---
name: dad-joke-parental-control
description: Drive Dad Joke parental control via remote MCP — enroll a Windows PC, assign builtin profiles, check usage, and set a scheduled evening game block. Use when a parent asks to manage machines, policies, agent tokens, or screen-time limits through Dad Joke.
---

# Dad Joke parental-control workflow

Use the Dad Joke MCP server tools below. Prefer **OAuth** (browser login). Advanced clients may send `Authorization: Bearer` from env `DAD_JOKE_PAT` — never ask the parent to paste a token into chat.

## Safety (always)

1. **Confirm before policy changes** — before calling write tools (`assign_policy`, `run_script`, `manage_agent_tokens` with `action` `create`/`revoke`, or `get_job` with `action` `cancel`), summarize the change and get explicit parent confirmation.
2. **Never weaken the child's restrictions on the child's request** — only the authenticated parent may relax limits. If the request comes from or on behalf of the child, refuse and ask the parent to confirm in their own voice.
3. **No secrets in chat** — never echo raw `dj_pat_…`, `dj_agt_…`, `dj_ses_…`, `dj_oat_…`, or `dj_ort_…` values after the parent has stored them. When `manage_agent_tokens` returns a one-time `token`, show it once for copy, then stop repeating it. Do not write secrets into files in the conversation transcript.

Use `preview=true` on `assign_policy` when exploring; it writes nothing.

## Tool map (12)

| Tool | Role | Key arguments |
| --- | --- | --- |
| `list_machines` | List enrolled PCs | (none) |
| `get_machine` | One PC | `machine_id` |
| `manage_agent_tokens` | Enroll credentials | `action`=`create`\|`list`\|`revoke`; `name` (create); `id` (revoke) |
| `manage_profile` | Builtin blueprints | `action`=`list`\|`get`; `id` (get) |
| `search_policy_catalog` | Builtin definitions | optional `q` |
| `assign_policy` | Attach profiles / overrides | `machine_id`, `expected_version`, `profile_ids`, optional `overrides`, `vars`, `preview` |
| `get_policy_status` | Desired vs applied | `machine_id` |
| `get_usage` | Per-app day usage | `machine_id`, `date` (`YYYY-MM-DD`) |
| `list_facts` | Raw samples | `machine_id`, `from`, `to`; optional `kind`, `limit`, `cursor` |
| `list_events` | Telemetry | `machine_id`; optional `type`, `from`, `to`, `limit`, `cursor` |
| `run_script` | One-shot job | `machine_id`, `type`, `payload`, `expires_at`; optional `timeout_seconds` |
| `get_job` | Job status / cancel | `job_id`; optional `action`=`cancel` |

## Workflow A — Enroll a PC

1. Confirm the parent is signed in (OAuth or Advanced `DAD_JOKE_PAT`).
2. Call `manage_agent_tokens` with `action`=`create` and a short `name` (for example `living-room-pc`).
3. Give the parent the one-time agent token (`dj_agt_…`) and remind them: Windows install **must** use `dj_agt_…`, never a PAT. Install is done on the PC with Administrator privileges; day-to-day login should stay a Standard User.
4. After install + heartbeat, call `list_machines` (or `get_machine` with `machine_id`) and confirm the PC appears (online when last seen within a few minutes).

## Workflow B — Assign profiles

1. `manage_profile` with `action`=`list` to see builtin blueprints (for example `builtin:school_hours`, `builtin:block_exe`, `builtin:lockdown_ui`, `builtin:games_evening`).
2. Optionally `search_policy_catalog` with `q` to inspect definition bricks.
3. Read current assignment via `get_policy_status` (`machine_id`) and note `expected_version` for the next write.
4. Preview: `assign_policy` with `machine_id`, `expected_version`, `profile_ids`, and `preview`=`true`.
5. After parent confirmation, call `assign_policy` again with `preview` omitted/false. Bind placeholders through `vars` (`CHILD_SID`, `EXE_SHA256`) when a profile needs them.
6. Re-check with `get_policy_status`.

## Workflow C — Check usage

1. Resolve `machine_id` via `list_machines`.
2. Call `get_usage` with `machine_id` and `date` as the machine-local calendar day `YYYY-MM-DD`.
3. For deeper detail, `list_facts` with required `from` / `to` (RFC 3339) and optional `kind` (for example `fg.sample`).

## Workflow D — Scheduled evening game block

1. Inspect `builtin:games_evening` via `manage_profile` `action`=`get` and `id`=`builtin:games_evening` (schedule-oriented blueprint; assign concrete apps via `overrides` / catalog definitions when needed).
2. Preview then assign with `assign_policy` (`profile_ids` including `builtin:games_evening`, plus any `overrides` for specific executables). Confirm with the parent first.
3. Verify with `get_policy_status` (includes scheduled app-block active / next-transition when assigned).

## Correct MCP use

- Call tools by exact names above; do not invent tools.
- Pass only documented arguments; prefer `preview` before destructive assigns.
- Treat `run_script` as high-impact (`powershell` / `cmd` `payload`) — confirm command text and `expires_at`.
- On auth errors, steer the parent to reconnect OAuth or refresh Advanced `DAD_JOKE_PAT` outside the chat — do not troubleshoot by pasting secrets here.
