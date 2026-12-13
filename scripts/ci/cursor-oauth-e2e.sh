#!/usr/bin/env bash
# E2E: Cursor plugin MCP OAuth discovery against the locally built dad-joke
# server — PRM + AS metadata, DCR, authorization-code + PKCE (reuses #100 flow),
# tools/list contract vs Cursor skill/rule refs.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/scripts/ci/lib.sh"

PKG="${CURSOR_PLUGIN_ROOT:-${ROOT}/plugins/cursor}"
BASE_URL="${DAD_JOKE_BASE_URL:-http://127.0.0.1:8080}"
HOSTED_ORIGIN="https://dj.barzoj.co"

need_cmd curl
need_cmd python3

python3 - <<'PY' "${PKG}" "${BASE_URL}" "${HOSTED_ORIGIN}" "${ROOT}"
import base64, hashlib, json, re, secrets, sys, urllib.error, urllib.parse, urllib.request
from http.cookiejar import CookieJar
from pathlib import Path

pkg = Path(sys.argv[1])
base = sys.argv[2].rstrip("/")
hosted = sys.argv[3].rstrip("/")
root = Path(sys.argv[4])

mcp = json.loads((pkg / "mcp.json").read_text(encoding="utf-8"))
servers = mcp["mcpServers"]
assert len(servers) == 1, "want exactly one MCP server"
srv = next(iter(servers.values()))
assert srv.get("type") in ("http", "streamable-http"), srv.get("type")
# OAuth primary: committed package must not ship fixed Authorization headers.
headers = srv.get("headers") or {}
auth_hdr = headers.get("Authorization") or headers.get("authorization") or ""
if auth_hdr and "${" not in auth_hdr:
    raise SystemExit("Cursor mcp.json must not hardcode Authorization; OAuth is primary")

def rewrite(url: str) -> str:
    if not url.startswith(hosted):
        raise SystemExit(f"manifest URL must be under {hosted}, got {url}")
    return base + url[len(hosted) :]

mcp_url = rewrite(srv["url"])
# Cursor discovers OAuth from the MCP origin (no OpenAI auth block in mcp.json).
as_base = rewrite(hosted)
authorize_url = as_base + "/oauth/authorize"
token_url = as_base + "/oauth/token"
registration_url = as_base + "/oauth/register"
resource = mcp_url

def http(method, url, *, data=None, headers=None, form=None):
    hdrs = dict(headers or {})
    body = None
    if form is not None:
        body = urllib.parse.urlencode(form).encode()
        hdrs.setdefault("Content-Type", "application/x-www-form-urlencoded")
    elif data is not None:
        body = data if isinstance(data, (bytes, bytearray)) else json.dumps(data).encode()
        hdrs.setdefault("Content-Type", "application/json")
    req = urllib.request.Request(url, data=body, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.getcode(), dict(resp.headers), resp.read()
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers), e.read()

print("==> protected resource metadata (Cursor discovery path)")
for path in ("/.well-known/oauth-protected-resource", "/.well-known/oauth-protected-resource/mcp"):
    code, _, raw = http("GET", as_base + path)
    if code != 200:
        raise SystemExit(f"{path} HTTP {code}: {raw[:400]!r}")
    pr = json.loads(raw.decode())
    if pr.get("resource") != resource:
        raise SystemExit(f"{path} resource={pr.get('resource')!r} want {resource!r}")
    servers_list = pr.get("authorization_servers") or []
    if as_base not in servers_list:
        raise SystemExit(f"{path} authorization_servers={servers_list!r} missing {as_base}")
print("protected-resource metadata ok")

def assert_as_matches_discovery(meta: dict) -> None:
    if meta.get("issuer") != as_base:
        raise SystemExit(f"issuer={meta.get('issuer')!r} want {as_base}")
    if meta.get("authorization_endpoint") != authorize_url:
        raise SystemExit(f"authorization_endpoint mismatch: {meta.get('authorization_endpoint')}")
    if meta.get("token_endpoint") != token_url:
        raise SystemExit(f"token_endpoint mismatch: {meta.get('token_endpoint')}")
    if meta.get("registration_endpoint") != registration_url:
        raise SystemExit(f"registration_endpoint mismatch: {meta.get('registration_endpoint')}")
    methods = meta.get("code_challenge_methods_supported") or []
    if "S256" not in methods:
        raise SystemExit(f"code_challenge_methods_supported missing S256: {methods}")

print("==> authorization server metadata")
code, _, raw = http("GET", as_base + "/.well-known/oauth-authorization-server")
if code != 200:
    raise SystemExit(f"AS metadata HTTP {code}: {raw[:400]!r}")
as_meta = json.loads(raw.decode())
assert_as_matches_discovery(as_meta)
print("authorization-server metadata ok")

print("==> negative: broken OAuth metadata document fails closed")
broken = dict(as_meta)
broken["registration_endpoint"] = as_base + "/oauth/register-WRONG"
broken["issuer"] = as_base + "/evil"
try:
    assert_as_matches_discovery(broken)
except SystemExit as e:
    print(f"broken metadata rejected as expected: {e}")
else:
    raise SystemExit("broken AS metadata document was accepted")

print("==> register test parent")
suffix = secrets.token_hex(5)
email = f"cursor-ci-{suffix}@example.com"
password = f"Cursor!{suffix}Aa1"
tenant = f"cursor-ci-{suffix}"
code, _, raw = http(
    "POST",
    f"{base}/v1/auth/register",
    data={"email": email, "password": password, "tenant_name": tenant},
)
if code not in (200, 201):
    raise SystemExit(f"register HTTP {code}: {raw[:400]!r}")
print("parent registered")

print("==> dynamic client registration (reuse #100 PKCE harness)")
redir = "http://127.0.0.1:39202/callback"
reg_body = {
    "redirect_uris": [redir],
    "client_name": "cursor-plugins-ci",
    "token_endpoint_auth_method": "none",
}
code, _, raw = http("POST", registration_url, data=reg_body)
if code != 201:
    raise SystemExit(f"DCR HTTP {code}: {raw[:400]!r}")
reg = json.loads(raw.decode())
client_id = reg.get("client_id")
if not client_id:
    raise SystemExit(f"DCR missing client_id: {raw[:400]!r}")
print(f"DCR ok client_id={client_id}")

print("==> authorization-code + PKCE")
verifier = secrets.token_urlsafe(64)
challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
state = "st-" + secrets.token_hex(8)
q = urllib.parse.urlencode(
    {
        "response_type": "code",
        "client_id": client_id,
        "redirect_uri": redir,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
        "resource": resource,
        "scope": "mcp",
        "state": state,
    }
)
cj = CookieJar()
opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj))

def open_req(req):
    try:
        resp = opener.open(req, timeout=30)
        return resp.getcode(), dict(resp.headers), resp.read(), resp.geturl()
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers), e.read(), getattr(e, "url", "")

login_req = urllib.request.Request(authorize_url + "?" + q, method="GET")
code, hdrs, raw, _ = open_req(login_req)
if code != 200:
    raise SystemExit(f"authorize GET HTTP {code}: {raw[:400]!r}")
html = raw.decode(errors="replace")
m = re.search(r'name="csrf"\s+value="([^"]+)"', html)
if not m:
    m = re.search(r"name='csrf'\s+value='([^']+)'", html)
if not m:
    raise SystemExit("login form missing csrf")
csrf = m.group(1)
form = {
    "response_type": "code",
    "client_id": client_id,
    "redirect_uri": redir,
    "code_challenge": challenge,
    "code_challenge_method": "S256",
    "resource": resource,
    "scope": "mcp",
    "state": state,
    "csrf": csrf,
    "email": email,
    "password": password,
}

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None

opener2 = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj), NoRedirect())
post = urllib.request.Request(
    authorize_url,
    data=urllib.parse.urlencode(form).encode(),
    headers={"Content-Type": "application/x-www-form-urlencoded"},
    method="POST",
)
try:
    resp = opener2.open(post, timeout=30)
    raise SystemExit(f"authorize POST expected 302, got {resp.getcode()}")
except urllib.error.HTTPError as e:
    if e.code not in (302, 303, 307):
        raise SystemExit(f"authorize POST HTTP {e.code}: {e.read()[:400]!r}")
    loc = e.headers.get("Location") or ""
if not loc.startswith(redir):
    raise SystemExit(f"authorize redirect not to redirect_uri: {loc!r}")
lu = urllib.parse.urlparse(loc)
qs = urllib.parse.parse_qs(lu.query)
if qs.get("state", [None])[0] != state:
    raise SystemExit(f"state mismatch: {qs}")
code_val = qs.get("code", [None])[0]
if not code_val:
    raise SystemExit(f"missing code in {loc}")
print("authorization code issued")

tok_code, _, tok_raw = http(
    "POST",
    token_url,
    form={
        "grant_type": "authorization_code",
        "code": code_val,
        "redirect_uri": redir,
        "client_id": client_id,
        "code_verifier": verifier,
        "resource": resource,
    },
)
if tok_code != 200:
    raise SystemExit(f"token HTTP {tok_code}: {tok_raw[:400]!r}")
tokens = json.loads(tok_raw.decode())
access = tokens.get("access_token") or ""
if not access.startswith("dj_oat_"):
    raise SystemExit(f"unexpected access token prefix: {access[:20]!r}")
print("token exchange ok")

print("==> tools/list with OAuth access token")
mcp_body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}}).encode()
req = urllib.request.Request(
    mcp_url,
    data=mcp_body,
    headers={
        "Authorization": f"Bearer {access}",
        "Content-Type": "application/json",
        "Accept": "application/json, text/event-stream",
    },
    method="POST",
)
try:
    with urllib.request.urlopen(req, timeout=30) as resp:
        mcp_raw = resp.read()
        mcp_code = resp.getcode()
except urllib.error.HTTPError as e:
    raise SystemExit(f"tools/list HTTP {e.code}: {e.read()[:400]!r}") from e
if mcp_code != 200:
    raise SystemExit(f"tools/list HTTP {mcp_code}: {mcp_raw[:400]!r}")
payload = json.loads(mcp_raw.decode())
result = payload.get("result") or payload
tools = result.get("tools") or []
by_name = {}
for t in tools:
    name = t.get("name")
    if not name:
        continue
    by_name[name] = t

expected = {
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
if set(by_name) != expected:
    raise SystemExit(f"tool set drift: got={sorted(by_name)} want={sorted(expected)}")

missing_desc = [n for n, t in by_name.items() if not (t.get("description") or "").strip()]
if missing_desc:
    raise SystemExit(f"tools missing description: {missing_desc}")

import subprocess

skill = pkg / "skills" / "dad-joke-parental-control" / "SKILL.md"
rule = pkg / "rules" / "dad-joke-parental-control.mdc"
refs_json = subprocess.check_output(
    [sys.executable, str(root / "scripts/ci/extract-tool-refs.py"), str(root), str(skill), str(rule)],
    text=True,
)
refs = json.loads(refs_json)
missing_tools = [n for n in refs["tools"] if n not in by_name]
if missing_tools:
    raise SystemExit(f"Cursor skill/rule references missing tools: {missing_tools}")
print(f"tools/list contract ok ({len(by_name)} tools; skill/rule refs={len(refs['tools'])})")

print("==> negative: unreachable MCP URL from manifest rewrite fails closed")
dead_mcp = rewrite(srv["url"]).rsplit(":", 1)[0] + ":1/mcp"
dead_req = urllib.request.Request(
    dead_mcp,
    data=mcp_body,
    headers={
        "Authorization": f"Bearer {access}",
        "Content-Type": "application/json",
        "Accept": "application/json, text/event-stream",
    },
    method="POST",
)
try:
    with urllib.request.urlopen(dead_req, timeout=2) as resp:
        raise SystemExit(f"unreachable MCP unexpectedly HTTP {resp.getcode()}")
except urllib.error.URLError as e:
    print(f"unreachable MCP failed as expected: {type(e).__name__}")
except TimeoutError as e:
    print(f"unreachable MCP failed as expected: {type(e).__name__}")

print("cursor-oauth-e2e passed")
PY
