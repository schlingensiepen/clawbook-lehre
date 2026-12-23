#!/bin/bash
# Smoke test of a built clawbook-lehre image ("start the thing").
#
#   deploy/smoke-test.sh <image> [expected-commit] [expected-version]
#
# Starts the image with a fresh home volume and checks: healthcheck, all
# tools (clawbook-check), build stamp with image version, SSH login as
# "student" with the key
# from the home volume, the CLI clawbook (JSON interface), the menu on SSH
# login and the GitHub question (also in front of wsm), the agent equipment
# (MCP servers, skills and instructions in all five agents, keys via
# "clawbook agenten schluessel", own entries kept, second sync idle), RDP
# port and
# XWayland display, browsers for playwright-cli, Playwright-MCP and
# notebooklm as "student", Samba share
# (read/write with the shown password), a second container started as
# the Windows script does (CLAWBOOK_RUNTIME=wslc, CLAWBOOK_SAMBA=0: no
# private key in the log, no Samba), and that keys survive recreating
# the container with the same home volume. Then the packages: source and
# key in the image, catalog of the real source clawbook-apt (needs the
# internet), kurs-inf installed and in the VS Code description, and the
# restore after recreating the container - online from the apt cache in the
# home volume, then without any network. The update offer at the start is
# tested with a stand-in package and a local source.
#
# Needs: docker, ssh, ssh-keygen. smbclient is used when installed,
# otherwise a throwaway Debian container provides it.
# Uses host ports 127.0.0.1:2222, :3390 and :4445; other ports via
# SMOKE_SSH_PORT, SMOKE_RDP_PORT, SMOKE_SMB_PORT.

set -euo pipefail

IMAGE=${1:?usage: smoke-test.sh <image> [expected-commit] [expected-version]}
EXPECTED_COMMIT=${2:-}
EXPECTED_VERSION=${3:-}
NAME=clawbook-smoke-$$
VOLUME=${NAME}-home
# Second container: started the way the Windows script starts it under WSLC.
WSLC_NAME=${NAME}-wslc
WSLC_VOLUME=${WSLC_NAME}-home
WORK=$(mktemp -d)
SSH_PORT=${SMOKE_SSH_PORT:-2222}
RDP_PORT=${SMOKE_RDP_PORT:-3390}
SMB_PORT=${SMOKE_SMB_PORT:-4445}

cleanup() {
  docker rm -f "${NAME}" "${WSLC_NAME}" >/dev/null 2>&1 || true
  docker volume rm "${VOLUME}" "${WSLC_VOLUME}" >/dev/null 2>&1 || true
  rm -rf "${WORK}"
}
trap cleanup EXIT

fail() {
  echo "::error::$1"
  docker logs "${NAME}" 2>&1 | tail -n 80 || true
  exit 1
}

wslc_fail() {
  # like fail, with the log of the WSLC-style container
  echo "::error::$1"
  docker logs "${WSLC_NAME}" 2>&1 | tail -n 80 || true
  exit 1
}

run_container() {
  docker run -d --name "${NAME}" \
    -p "127.0.0.1:${SSH_PORT}:22" -p "127.0.0.1:${RDP_PORT}:3389" \
    -p "127.0.0.1:${SMB_PORT}:445" \
    -v "${VOLUME}:/home/student" "${IMAGE}" >/dev/null
}

wait_healthy() {
  # $1 = container (default: the main one)
  local status=unknown name=${1:-${NAME}}
  for _ in $(seq 1 60); do
    status=$(docker inspect -f '{{.State.Health.Status}}' "${name}")
    [ "${status}" = healthy ] && return 0
    sleep 2
  done
  # (not fail: that prints the log of the main container)
  echo "::error::container ${name} did not become healthy (status: ${status})"
  docker logs "${name}" 2>&1 | tail -n 80 || true
  exit 1
}

svc_down() {
  # $1 = container, $2 = service, $3 = seconds it must have been down
  # (default 0), $4 = seconds to wait at most (default 30). A service that
  # ends itself ("s6-svc -O", then exit) is still up for a moment after the
  # container reports healthy: wait for it instead of reading the state once.
  local state="" min=${3:-0}
  for _ in $(seq 1 "${4:-30}"); do
    state=$(docker exec "$1" /command/s6-svstat "/run/service/$2" 2>&1) || true
    if [[ ${state} =~ ^down[^,]*[[:space:]]([0-9]+)\ seconds ]] && [ "${BASH_REMATCH[1]}" -ge "${min}" ]; then
      return 0
    fi
    sleep 1
  done
  echo "service $2: ${state}"
  return 1
}

ssh_run() {
  ssh -i "${WORK}/key" -p "${SSH_PORT}" -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o LogLevel=ERROR \
      student@127.0.0.1 "$@"
}

smb() {
  if command -v smbclient >/dev/null; then
    (cd "${WORK}" && smbclient "$@")
  else
    docker run --rm --network host -v "${WORK}:/work" -w /work debian:trixie-slim \
      bash -c 'apt-get update -qq >/dev/null && apt-get install -y -qq smbclient >/dev/null && smbclient "$@"' \
      smbclient "$@"
  fi
}

docker volume create "${VOLUME}" >/dev/null
run_container
wait_healthy
echo "healthy"

docker exec "${NAME}" clawbook-check || fail "clawbook-check reported missing tools"
if [ -n "${EXPECTED_COMMIT}" ]; then
  docker exec "${NAME}" grep -q "commit=${EXPECTED_COMMIT}" /etc/clawbook-build \
    || fail "build stamp does not match ${EXPECTED_COMMIT}"
fi
# Image version: in the build stamp and in "clawbook status" (not "unbekannt").
version=$(docker exec "${NAME}" sed -n 's/^version=//p' /etc/clawbook-build)
[ -n "${version}" ] || fail "build stamp has no image version"
if [ -n "${EXPECTED_VERSION}" ] && [ "${version}" != "${EXPECTED_VERSION}" ]; then
  fail "image version is ${version}, expected ${EXPECTED_VERSION}"
fi
out=$(docker exec "${NAME}" clawbook status) || fail "clawbook status failed"
grep -qF "Image-Version:  ${version}" <<<"${out}" \
  || fail "clawbook status does not show the image version ${version}: ${out}"
echo "image version ok (${version})"

# SSH with the key the init step created.
docker cp "${NAME}:/home/student/.ssh/id_ed25519" "${WORK}/key" >/dev/null
chmod 600 "${WORK}/key"
first=$(ssh-keygen -lf "${WORK}/key")
# (capture first: "docker logs | grep -q" fails under pipefail when grep
# stops reading early)
logs=$(docker logs "${NAME}" 2>&1)
grep -q "BEGIN OPENSSH PRIVATE KEY" <<<"${logs}" \
  || fail "start script did not show the private key"
ssh_run 'whoami && clawbook-check --quiet && tmux -V' || fail "SSH login as student failed"
echo "ssh ok"

# CLI clawbook: JSON interface (as student via SSH and as root via exec).
json_ok() {
  # $1 = JSON text, $2 = Python expression over d that must be true
  docker exec -i "${NAME}" python3 -c \
    "import json,sys; d=json.load(sys.stdin); sys.exit(0 if ($2) else 1)" <<<"$1"
}
out=$(ssh_run 'clawbook status --json') || fail "clawbook status --json failed"
json_ok "${out}" 'int(d["schnittstelle"]) >= 1 and sorted(d["dienste"]) == ["smbd", "sshd", "weston"] and all(d["dienste"].values())' \
  || fail "clawbook status --json: invalid JSON, interface < 1 or a service down"
out=$(docker exec "${NAME}" clawbook status --json) || fail "clawbook status --json as root failed"
json_ok "${out}" 'd["benutzer"] == "student"' || fail "clawbook status --json as root: bad JSON"
out=$(ssh_run 'clawbook check --json') || fail "clawbook check --json reported missing tools"
json_ok "${out}" 'isinstance(d, list) and len(d) > 0 and all(t["ok"] for t in d)' \
  || fail "clawbook check --json: invalid JSON"
ssh_run 'rm -f ~/.clawbook/stand.json && clawbook stand --write >/dev/null' \
  || fail "clawbook stand --write failed"
out=$(ssh_run 'cat ~/.clawbook/stand.json') || fail "clawbook stand --write wrote no stand.json"
json_ok "${out}" 'd["format"] == 2 and d["kurse"] == [] and d["pakete"] == [] and d["ausstehend"] == [] and "kennung" not in d' \
  || fail "stand.json: unexpected content"
ssh_run "test \"\$(stat -c %U ~/.clawbook/stand.json)\" = student" \
  || fail "stand.json does not belong to student"
out=$(ssh_run 'clawbook kurs vscode clawbook --json') || fail "clawbook kurs vscode clawbook failed"
json_ok "${out}" 'd["format"] == 1 and d["kennung"] == "clawbook"' \
  || fail "clawbook kurs vscode clawbook: unexpected content"
# The built-in course description must match windows/vscodepack/clawbook.json.
pack_json=$(dirname "$0")/../windows/vscodepack/clawbook.json
if [ -f "${pack_json}" ]; then
  docker exec -i "${NAME}" python3 -c \
    'import json,sys; a=json.load(open("/usr/share/clawbook/kurse/clawbook/vscode.json")); sys.exit(0 if a == json.load(sys.stdin) else 1)' \
    <"${pack_json}" || fail "built-in course description differs from windows/vscodepack/clawbook.json"
fi
rc=0; out=$(ssh_run 'clawbook pakete --json') || rc=$?
if [ "${rc}" != 2 ] || ! json_ok "${out}" '"fehler" in d'; then
  fail "clawbook pakete --json without subcommand: expected exit 2 and a usage error"
fi
rc=0; out=$(ssh_run 'clawbook pakete add kurs-inf --json') || rc=$?
if [ "${rc}" != 2 ] || ! json_ok "${out}" '"--yes" in d["fehler"]'; then
  fail "clawbook pakete add without terminal and --yes did not refuse"
fi
out=$(ssh_run 'clawbook kurse --json') || fail "clawbook kurse --json failed"
json_ok "${out}" 'd == {"kurse": []}' || fail "clawbook kurse --json: expected no courses"
ssh_run 'clawbook key show --json' >/dev/null || fail "clawbook key show --json failed"
# The status interface stays as the Windows script knows it.
out=$(ssh_run 'clawbook status --json')
json_ok "${out}" 'sorted(d) == ["aufgerufen_als", "benutzer", "build", "dienste", "home", "image", "paket_cache", "schnittstelle", "wiederherstellung_details"] and d["schnittstelle"] == 2 and d["wiederherstellung_details"]["zustand"] == "keine"' \
  || fail "clawbook status --json: fields changed"
echo "cli ok"

# GitHub, menu on login, wsm wrapper. No gh login exists in the test, so
# every interactive path starts with the GitHub question.
ssh_tty() {
  # $1 = input typed into the terminal, rest = remote command (none: login)
  # TTY_TIMEOUT: time limit in seconds (default 90)
  local input=$1; shift
  printf '%b' "${input}" | timeout "${TTY_TIMEOUT:-90}" ssh -tt -i "${WORK}/key" -p "${SSH_PORT}" \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    student@127.0.0.1 "$@" 2>&1
}
# --json and missing terminals never ask.
# has PATTERN: the last output contains PATTERN (extended regex).
has() { grep -qE -- "$1" <<<"${out}"; }
out=$(ssh_tty '' 'clawbook github login --json; echo "rc=$?"')
if ! has 'rc=2' || ! has '"fehler"'; then
  fail "clawbook github login --json did not refuse at once: ${out}"
fi
out=$(ssh_tty '' 'clawbook github status --json; echo "rc=$?"')
if ! has '"angemeldet": false' || ! has 'rc=1'; then
  fail "clawbook github status --json: unexpected: ${out}"
fi
out=$(ssh_run 'clawbook </dev/null; echo "rc=$?"') || fail "clawbook without terminal failed"
if ! has 'rc=0' || has 'GitHub-Anmeldung'; then
  fail "clawbook without terminal asked for GitHub: ${out}"
fi
# "ssh clawbook <command>" (also with a terminal) gets no menu.
out=$(ssh_tty '' 'echo marker-ok')
if ! has 'marker-ok' || has 'clawbook - Menü|GitHub-Anmeldung'; then
  fail "menu shown for ssh with a command: ${out}"
fi
out=$(ssh_run 'echo marker-ok')
[ "${out}" = marker-ok ] || fail "ssh with a command printed more than its output: ${out}"
# Interactive login: GitHub question first (cancel), then the menu (end).
out=$(ssh_tty '2\n0\nexit\n')
if ! has 'GitHub-Anmeldung' || ! has 'clawbook - Menü' || ! has 'jederzeit wieder mit: clawbook'; then
  fail "SSH login did not open GitHub question and menu: ${out}"
fi
# Menu item 8 switches the menu on login off; the next login stays quiet.
ssh_tty '2\n8\n0\nexit\n' >/dev/null
ssh_run 'test -e ~/.clawbook/menue-beim-login-aus' || fail "menu item 8 did not switch the login menu off"
out=$(ssh_tty 'exit\n')
if has 'clawbook - Menü|GitHub-Anmeldung' || ! has 'öffnen Sie mit: clawbook'; then
  fail "menu shown although switched off: ${out}"
fi
ssh_tty '2\n8\n0\n' 'clawbook' >/dev/null
ssh_run 'test ! -e ~/.clawbook/menue-beim-login-aus' || fail "menu item 8 did not switch the login menu on again"
# wsm: wrapper in /usr/local/bin, real entry point elsewhere.
ssh_run 'test -x /opt/clawbook/tool-bin/wsm && head -c 2 /usr/local/bin/wsm | grep -q "#!"' \
  || fail "wsm wrapper or real wsm missing"
ssh_run 'wsm --help' >/dev/null || fail "wsm --help without terminal failed"
out=$(ssh_tty '2\nn\n' 'wsm; echo "rc=$?"')
if ! has 'richtet sich jetzt zum ersten Mal ein' || ! has 'rc=1'; then
  fail "wsm wrapper did not ask for GitHub first: ${out}"
fi
ssh_run 'test ! -e ~/.workspacemanager.yml' || fail "a wsm configuration was created"
echo "login ok"

# After the GitHub login, with a stand-in for gh (logged in as octo-student,
# id 4242, no name) and a separate global git config: git identity and the
# renewal of an old wsm configuration (single location ~/source).
# shellcheck disable=SC2016 # expands on the container side
FAKE='PATH=/tmp/fake-gh:$PATH GIT_CONFIG_GLOBAL=/tmp/fake-gitconfig'
ssh_run 'mkdir -p /tmp/fake-gh && cat > /tmp/fake-gh/gh && chmod +x /tmp/fake-gh/gh' <<'SH'
#!/bin/sh
case "$*" in
  "auth status"*) echo "github.com"; echo "  Logged in to github.com account octo-student"; exit 0 ;;
  "auth token"*) echo "gho_stand-in" ;;
  "api user --jq .login") echo "octo-student" ;;
  "api user") echo '{"login": "octo-student", "id": 4242, "name": ""}' ;;
  *) exit 1 ;;
esac
SH
out=$(ssh_run "${FAKE} clawbook github identitaet --json") || fail "clawbook github identitaet --json failed: ${out}"
json_ok "${out}" 'd["name"] == "octo-student" and d["email"] == "4242+octo-student@users.noreply.github.com" and d["aktion"] == "setzen" and not d["gesetzt"]' \
  || fail "git identity: unexpected proposal: ${out}"
out=$(ssh_tty '\n' "${FAKE} clawbook github identitaet; git config --file /tmp/fake-gitconfig user.email")
if ! has 'Diese Angaben für Git übernehmen\? \[J/n\]' || ! has '^4242\+octo-student@users\.noreply\.github\.com'; then
  fail "git identity was not set after Enter: ${out}"
fi
ssh_run 'git config --file /tmp/fake-gitconfig user.name "Someone Else"'
out=$(ssh_tty '\n' "${FAKE} clawbook github identitaet; git config --file /tmp/fake-gitconfig user.name")
if ! has 'Die Angaben aus GitHub übernehmen\? \[j/N\]' || ! has '^Someone Else'; then
  fail "git identity overwrote a different name without consent: ${out}"
fi
out=$(ssh_run "${FAKE} clawbook github identitaet --yes --json 2>/dev/null; git config --file /tmp/fake-gitconfig user.name")
if ! has '"gesetzt": false' || ! has '^Someone Else'; then
  fail "clawbook github identitaet --yes overwrote a different name: ${out}"
fi
ssh_run '! git config --global user.name' >/dev/null || fail "git identity test touched ~/.gitconfig"
ssh_run 'cat > ~/.workspacemanager.yml' <<'YML'
locations:
- path: ~/source
  git:
    url: ssh://git@github.com
    user: student
wsl:
  distro: Ubuntu
YML
out=$(ssh_run 'clawbook wsm status --json') || fail "clawbook wsm status --json failed"
json_ok "${out}" 'd["vorhanden"] and d["veraltet"] and not d["nicht_mehr_fragen"]' \
  || fail "old wsm configuration not detected: ${out}"
out=$(ssh_tty 'n\n' "${FAKE} clawbook wsm erneuern --vor-wsm; echo \"rc=\$?\"")
if ! has 'WorkspaceManager-Konfiguration .* ist veraltet' || ! has 'fragt nicht wieder' || ! has 'rc=0'; then
  fail "wsm renewal was not offered: ${out}"
fi
ssh_run 'test -e ~/.clawbook/wsm-konfiguration-behalten && grep -q "path: ~/source$" ~/.workspacemanager.yml' \
  || fail "declining the wsm renewal left no marker or changed the configuration"
out=$(ssh_tty '' "${FAKE} clawbook wsm erneuern --vor-wsm; echo \"rc=\$?\"")
if has 'veraltet' || ! has 'rc=0'; then
  fail "wsm renewal asked again after no: ${out}"
fi
out=$(ssh_run "${FAKE} clawbook wsm erneuern --yes --json") || fail "clawbook wsm erneuern --yes failed: ${out}"
json_ok "${out}" 'd["erneuert"] and not d["veraltet"] and ".workspacemanager.yml.alt-" in d["sicherung"]' \
  || fail "wsm renewal: unexpected result: ${out}"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e; f=~/.workspacemanager.yml
  grep -q "path: ~/source/github" "$f"; grep -q "path: ~/source/sandbox" "$f"
  grep -q "user: octo-student" "$f"; grep -q "email: 4242+octo-student@users.noreply.github.com" "$f"
  grep -q "path: ~/source$" "$f".alt-*
  test -f ~/source/samples/primer/README.md' \
  || fail "new wsm configuration, backup or projects not as expected"
ssh_run "${FAKE} /opt/clawbook/tool-bin/wsm config --validate" >/dev/null \
  || fail "wsm does not accept the renewed configuration"
ssh_run 'rm -rf /tmp/fake-gh /tmp/fake-gitconfig ~/.workspacemanager.yml ~/.workspacemanager.yml.alt-*'
# (~/.clawbook belongs to root; clawbook writes its markers there via sudo)
docker exec "${NAME}" rm -f /home/student/.clawbook/wsm-konfiguration-behalten
echo "git identity and wsm renewal ok"

# NotebookLM: without a login "nicht_angemeldet" (in check and as command,
# also as root); stored cookies only for notebook.google.com count as
# incomplete, and the repair copies them.
out=$(ssh_run 'clawbook check --json') || fail "clawbook check --json failed"
json_ok "${out}" '[t.get("zustand") for t in d if t["name"] == "notebooklm-anmeldung"] == ["nicht_angemeldet"]' \
  || fail "clawbook check --json: NotebookLM entry missing: ${out}"
rc=0; out=$(ssh_run 'clawbook notebooklm --json') || rc=$?
if [ "${rc}" != 1 ] || ! json_ok "${out}" 'd["zustand"] == "nicht_angemeldet"'; then
  fail "clawbook notebooklm --json: expected nicht_angemeldet: ${out}"
fi
rc=0; out=$(docker exec "${NAME}" clawbook notebooklm --json) || rc=$?
if [ "${rc}" != 1 ] || ! json_ok "${out}" 'd["zustand"] == "nicht_angemeldet"'; then
  fail "clawbook notebooklm --json as root: ${out}"
fi
out=$(ssh_tty 'n\n' 'clawbook notebooklm; echo "rc=$?"')
if ! has 'Jetzt anmelden' || ! has 'clawbook notebooklm anmelden' || ! has 'rc=1'; then
  fail "clawbook notebooklm does not offer the login: ${out}"
fi
rc=0; out=$(ssh_run 'clawbook notebooklm anmelden --json') || rc=$?
if [ "${rc}" != 2 ] || ! json_ok "${out}" '"fehler" in d'; then
  fail "clawbook notebooklm anmelden --json did not refuse: ${out}"
fi
ssh_run 'mkdir -p ~/.notebooklm/profiles/default && cat > ~/.notebooklm/profiles/default/storage_state.json' <<'JSON'
{"cookies": [
 {"name": "SID", "value": "stand-in", "domain": ".google.com", "path": "/", "expires": -1, "httpOnly": false, "secure": true, "sameSite": "Lax"},
 {"name": "__Secure-1PSIDTS", "value": "stand-in", "domain": ".google.com", "path": "/", "expires": -1, "httpOnly": true, "secure": true, "sameSite": "Lax"},
 {"name": "OSID", "value": "new", "domain": "notebook.google.com", "path": "/", "expires": -1, "httpOnly": true, "secure": true, "sameSite": "Lax"}],
 "origins": []}
JSON
out=$(ssh_run 'clawbook check --json') || fail "clawbook check --json failed"
json_ok "${out}" '[t.get("zustand") for t in d if t["name"] == "notebooklm-anmeldung"] == ["unvollstaendig"]' \
  || fail "clawbook check --json: incomplete NotebookLM login not detected: ${out}"
rc=0; out=$(ssh_run 'clawbook notebooklm --json') || rc=$?
json_ok "${out}" 'd["zustand"] == "unvollstaendig" and d["reparierbar"] and "repariert" not in d' \
  || fail "clawbook notebooklm --json: expected unvollstaendig, repairable: ${out}"
rc=0; out=$(ssh_run 'clawbook notebooklm --yes --json') || rc=$?
json_ok "${out}" 'd["repariert"] and not d["reparierbar"]' \
  || fail "clawbook notebooklm --yes did not repair the cookies: ${out}"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'cd ~/.notebooklm/profiles/default && grep -q "notebooklm.google.com" storage_state.json && test "$(stat -c %a storage_state.json)" = 600 && ! ls ./*.bak ./*.neu 2>/dev/null && rm -rf ~/.notebooklm' \
  || fail "notebooklm-fix-cookies did not copy the cookies (atomically, 0600, without backup)"
echo "notebooklm ok"

# Sample project in the WorkspaceManager layout, a git repo owned by student.
ssh_run 'git -C ~/source/samples/primer log --oneline -1 && test -f ~/source/samples/primer/README.md' \
  || fail "sample project ~/source/samples/primer missing"
echo "sample ok"

# ~/.local/bin is in the search path of every kind of shell, also when the
# folder is created after the shell started (programs installed into the
# home, e.g. "npm install -g --prefix ~/.local").
# shellcheck disable=SC2016 # expands on the container side
out=$(ssh_run 'set -e; test ! -e ~/.local/bin/smoke-local
  mkdir -p ~/.local/bin && printf "#!/bin/sh\necho local-ok\n" > ~/.local/bin/smoke-local && chmod +x ~/.local/bin/smoke-local
  echo "cmd=$(smoke-local)"
  env -i HOME=/home/student PATH=/usr/bin:/bin bash -lc "echo login=\$(smoke-local)"
  env -i HOME=/home/student PATH=/usr/bin:/bin PS1=x bash -ic "echo interactive=\$(smoke-local)" 2>/dev/null
  rm ~/.local/bin/smoke-local') || fail "the folder .local/bin of the home is not in the search path: ${out}"
for kind in cmd login interactive; do
  has "^${kind}=local-ok$" || fail "the folder .local/bin of the home is missing in the search path of the ${kind} shell: ${out}"
done
echo "search path ok"

# Agent equipment: after the start the service has carried MCP servers,
# skills and instructions into all five agents; Stitch and Wiki.js wait
# for their keys.
agenten_done() {
  for _ in $(seq 1 90); do
    out=$(ssh_run 'clawbook agenten status --json' 2>/dev/null) || true
    json_ok "${out}" 'd["letzter_sync"] is not None' 2>/dev/null && return 0
    sleep 2
  done
  return 1
}
agenten_done || fail "agent sync did not run after the start: ${out}"
json_ok "${out}" 'all(r["agenten"][a] == "eingetragen" for r in d["eintraege"] if r["name"] in ("playwright", "playwright-cli", "notebooklm", "graphify", "werkzeuge") for a in ("claude", "codex", "copilot", "opencode", "agy")) and {r["name"] for r in d["eintraege"]} >= {"playwright", "stitch", "wikijs", "playwright-cli", "notebooklm", "graphify", "werkzeuge"} and all(set(r["agenten"].values()) == {"schluessel_fehlt"} for r in d["eintraege"] if r["name"] in ("stitch", "wikijs")) and d["letzter_sync"]["ok"]' \
  || fail "clawbook agenten status: unexpected after the start: ${out}"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e
  claude mcp list </dev/null | grep -q "^playwright: playwright-mcp --headless --user-data-dir /home/student/.cache/ms-playwright-mcp/profile-claude"
  codex mcp list --json </dev/null | python3 -c "import json,sys; sys.exit(0 if any(s[\"name\"] == \"playwright\" for s in json.load(sys.stdin)) else 1)"
  copilot mcp list --json </dev/null | python3 -c "import json,sys; sys.exit(0 if \"playwright\" in json.load(sys.stdin)[\"mcpServers\"] else 1)"
  timeout 120 opencode mcp list </dev/null 2>&1 | grep -q "playwright"
  agy mcp list </dev/null | grep -q "^playwright "
  for s in playwright-cli notebooklm graphify; do
    for d in ~/.claude/skills ~/.agents/skills ~/.gemini/config/skills; do test -f "$d/$s/SKILL.md"; done
  done
  for f in ~/.claude/CLAUDE.md ~/.codex/AGENTS.md ~/.copilot/copilot-instructions.md ~/.config/opencode/AGENTS.md; do
    grep -q ">>> clawbook agenten sync >>>" "$f"; grep -q "WorkspaceManager" "$f"
  done
  grep -q "trigger: always_on" ~/.gemini/config/rules/clawbook.md
  grep -q "WorkspaceManager" ~/.gemini/config/rules/clawbook.md
  ! claude mcp get stitch </dev/null >/dev/null 2>&1
  ! grep -q stitch ~/.codex/config.toml ~/.copilot/mcp-config.json ~/.config/opencode/opencode.json ~/.gemini/config/mcp_config.json
  test ! -e ~/CLAUDE.md && test ! -e ~/.opencode && test ! -e ~/GEMINI.md
  test -z "$(find ~ -maxdepth 3 -user root -not -path "$HOME/.clawbook*")"' \
  || fail "agent equipment after the start: MCP, skills or instructions missing, Stitch present or files of root in the home"
out=$(ssh_run 'clawbook agenten sync') || fail "clawbook agenten sync failed: ${out}"
if ! has 'Alles aktuell, nichts geändert' || ! has 'stitch .*fehlt STITCH_API_KEY' || ! has 'clawbook agenten schluessel STITCH_API_KEY'; then
  fail "clawbook agenten sync: expected no change and the missing Stitch key: ${out}"
fi
# A shared Playwright-MCP profile of an older image is copied into an agent
# profile that does not exist yet: without locks and caches, the newest by
# its cookie file; the source stays as it is. A folder without cookie and
# preference files never wins, however new it is (the start of the
# container touches a folder when it removes a stale lock).
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e; b=~/.cache/ms-playwright-mcp
  rm -rf "$b/profile-codex" "$b"/mcp-*
  mkdir -p "$b/mcp-chromium-abc1234/Default" "$b/mcp-chromium-abc1234/Cache" "$b/mcp-chrome-for-testing-0000000/Default"
  echo alt > "$b/mcp-chrome-for-testing-0000000/Default/Cookies"
  touch -d "2 days ago" "$b/mcp-chrome-for-testing-0000000/Default/Cookies"
  echo smoke-cookie > "$b/mcp-chromium-abc1234/Default/Cookies"
  touch -d "1 day ago" "$b/mcp-chromium-abc1234/Default/Cookies"
  touch "$b/mcp-chromium-abc1234/Cache/x"
  mkdir -p "$b/mcp-chrome-0000000/Default"
  ln -s "oldhost-4711" "$b/mcp-chromium-abc1234/SingletonLock"
  touch -d "3 days ago" "$b/mcp-chromium-abc1234"
  mkdir "$b/.neu-codex-smoke"' || fail "could not prepare an old Playwright-MCP profile"
out=$(ssh_run 'clawbook agenten sync') || fail "clawbook agenten sync (profile adoption) failed: ${out}"
has 'Browser-Profil des Playwright-MCP übernommen \(mcp-chromium-abc1234 -> profile-codex\)' \
  || fail "clawbook agenten sync did not adopt the old Playwright-MCP profile: ${out}"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e; b=~/.cache/ms-playwright-mcp
  grep -qx smoke-cookie "$b/profile-codex/Default/Cookies"
  test -z "$(find "$b/profile-codex" -name "Singleton*" -o -name Cache)"
  test ! -e "$b/.neu-codex-smoke"
  grep -qx smoke-cookie "$b/mcp-chromium-abc1234/Default/Cookies"
  test -L "$b/mcp-chromium-abc1234/SingletonLock" && test -f "$b/mcp-chromium-abc1234/Cache/x"
  rm -rf "$b"/mcp-*' || fail "adopted Playwright-MCP profile: wrong content, or the source was changed"
out=$(ssh_run 'clawbook agenten sync') || fail "clawbook agenten sync failed: ${out}"
has 'Alles aktuell, nichts geändert' || fail "clawbook agenten sync after the profile adoption is not idle: ${out}"
# OpenCode's JSONC: removing an entry (also the last one of the object)
# keeps the comments around it.
ssh_run 'python3 -I -' <<'PY' || fail "removing an MCP entry from JSONC lost a comment or broke the file"
import importlib.machinery, importlib.util, sys
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("cb", "/usr/local/bin/clawbook")
cb = importlib.util.module_from_spec(importlib.util.spec_from_loader("cb", loader))
loader.exec_module(cb)
for text in ('{\n  "mcp": {\n    "a": {"x": 1},\n    // keep\n    "b": {"y": 2}\n  }\n}\n',
             '{\n  "mcp": {\n    // keep\n    "b": {"y": 2}\n  }\n}\n',
             '{\n  "mcp": {\n    "b": 2,\n    // keep\n    "a": 1\n  }\n}\n',
             '{"mcp": {"a": 1, /* keep */ "b": 2}}'):
    new = cb.jsonc_remove(text, ["mcp", "b"])
    data = cb.jsonc_data(cb.jsonc_parse(new))
    assert "b" not in data["mcp"] and "keep" in new, new
    assert ("a" in data["mcp"]) == ('"a"' in text), new
    again = cb.jsonc_data(cb.jsonc_parse(cb.jsonc_set(new, ["mcp", "b"], {"z": 1})))
    assert again["mcp"]["b"] == {"z": 1}, new
PY
# Own entries with other names survive (also comments in Codex' TOML and
# OpenCode's JSONC); then the key for Stitch, given on stdin.
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e
  claude mcp add -s user eigener -- echo eigen </dev/null >/dev/null
  printf "\n# eigener Kommentar\n[mcp_servers.eigener]\ncommand = \"echo\"\n" >> ~/.codex/config.toml
  copilot mcp add eigener -- echo eigen </dev/null >/dev/null
  agy mcp add eigener echo eigen </dev/null >/dev/null
  python3 - <<PY
import json
p = "/home/student/.config/opencode/opencode.json"
d = json.load(open(p))
d["mcp"]["eigener"] = {"type": "local", "command": ["echo", "eigen"]}
open(p, "w").write(json.dumps(d, indent=2).replace("{\n", "{\n  // eigener Kommentar\n", 1) + "\n")
PY' || fail "could not add own MCP entries"
out=$(ssh_run 'printf "smoke-schluessel-4711\n" | clawbook agenten schluessel STITCH_API_KEY') \
  || fail "clawbook agenten schluessel STITCH_API_KEY failed: ${out}"
if ! has 'Schlüssel STITCH_API_KEY gespeichert' || ! has 'Claude Code: +MCP stitch eingetragen' || has 'smoke-schluessel-4711'; then
  fail "clawbook agenten schluessel: unexpected output (or the key was shown): ${out}"
fi
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e
  test "$(stat -c "%U %a" ~/.clawbook/secrets)" = "student 600"
  python3 - <<PY
import json, tomllib
h = "/home/student/"
claude = json.load(open(h + ".claude.json"))["mcpServers"]
assert claude["stitch"]["headers"] == {"X-Goog-Api-Key": "\${STITCH_API_KEY}"}, claude
codex = tomllib.load(open(h + ".codex/config.toml", "rb"))["mcp_servers"]
assert codex["stitch"]["env_http_headers"] == {"X-Goog-Api-Key": "STITCH_API_KEY"}, codex
copilot = json.load(open(h + ".copilot/mcp-config.json"))["mcpServers"]
assert copilot["stitch"]["headers"] == {"X-Goog-Api-Key": "\${STITCH_API_KEY}"}, copilot
oc_text = open(h + ".config/opencode/opencode.json").read()
assert "// eigener Kommentar" in oc_text and "{env:STITCH_API_KEY}" in oc_text, oc_text
agy = json.load(open(h + ".gemini/config/mcp_config.json"))["mcpServers"]
assert agy["stitch"]["headers"] == {"X-Goog-Api-Key": "smoke-schluessel-4711"}, agy
for servers in (claude, codex, copilot, agy):
    assert "eigener" in servers and "playwright" in servers, servers
assert "eigener" in oc_text
assert "# eigener Kommentar" in open(h + ".codex/config.toml").read()
PY
  test "$(stat -c %a ~/.gemini/config/mcp_config.json)" = 600
  codex mcp list --json </dev/null >/dev/null
  timeout 120 opencode mcp list </dev/null 2>&1 | grep -q stitch' \
  || fail "Stitch not carried into every agent, or own entries lost"
# The key reaches every kind of shell: ssh with a command, login shell,
# interactive shell, docker exec (BASH_ENV) - but never root.
# shellcheck disable=SC2016 # expands on the container side
out=$(ssh_run 'echo "cmd=$STITCH_API_KEY"
  env -i HOME=/home/student PATH=/usr/bin:/bin bash -lc "echo login=\$STITCH_API_KEY"
  env -i HOME=/home/student PATH=/usr/bin:/bin PS1=x bash -ic "echo interactive=\$STITCH_API_KEY" 2>/dev/null
  tmux new-session -d -s keytest "echo tmux=\$STITCH_API_KEY > /tmp/keytest; sleep 1"; sleep 2; cat /tmp/keytest; rm -f /tmp/keytest')
for kind in cmd login interactive tmux; do
  has "^${kind}=smoke-schluessel-4711$" || fail "STITCH_API_KEY missing in the ${kind} shell: ${out}"
done
# shellcheck disable=SC2016 # expands on the container side
[ "$(docker exec -u student "${NAME}" bash -c 'echo "$STITCH_API_KEY"')" = smoke-schluessel-4711 ] \
  || fail "STITCH_API_KEY missing for docker exec as student"
# shellcheck disable=SC2016 # expands on the container side
[ -z "$(docker exec "${NAME}" bash -c 'echo "${STITCH_API_KEY:-}"')" ] \
  || fail "root sees the student's key"
out=$(ssh_run 'clawbook agenten status; clawbook agenten status --json')
has 'smoke-schluessel-4711' && fail "clawbook agenten status shows the key"
# A second sync changes nothing (files identical).
before=$(ssh_run 'md5sum ~/.claude.json ~/.codex/config.toml ~/.copilot/mcp-config.json ~/.config/opencode/opencode.json ~/.gemini/config/mcp_config.json ~/.claude/CLAUDE.md ~/.codex/AGENTS.md ~/.gemini/config/rules/clawbook.md')
out=$(ssh_run 'clawbook agenten sync --json') || fail "second clawbook agenten sync failed: ${out}"
json_ok "${out}" 'not d["geaendert"] and d["ok"] and [w["name"] for w in d["weggelassen"]] == ["wikijs"]' \
  || fail "second clawbook agenten sync changed something: ${out}"
[ "$(ssh_run 'md5sum ~/.claude.json ~/.codex/config.toml ~/.copilot/mcp-config.json ~/.config/opencode/opencode.json ~/.gemini/config/mcp_config.json ~/.claude/CLAUDE.md ~/.codex/AGENTS.md ~/.gemini/config/rules/clawbook.md')" = "${before}" ] \
  || fail "second clawbook agenten sync rewrote files"
# The key never shows up outside ~/.clawbook/secrets (backups in
# ~/.clawbook/agenten/sicherung may hold it, 0600) nor in the start log.
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'test "$(stat -c %a ~/.clawbook/agenten-stand.json)" = 600 && ! grep -rq smoke-schluessel-4711 --exclude=secrets --exclude-dir=sicherung --exclude-dir=apt ~/.clawbook 2>/dev/null' \
  || fail "the key appears in ~/.clawbook outside secrets, or agenten-stand.json is not 0600"
# (capture first: under pipefail a "docker logs | grep -q" that finds the key
# may end non-zero, and the leak would pass)
key_logs=$(docker logs "${NAME}" 2>&1)
grep -q smoke-schluessel-4711 <<<"${key_logs}" && fail "the key appears in the container log"
# A broken config.toml of the student: sync reports it and leaves the file
# byte for byte as it is (here while removing the key, so a change is due).
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'cp ~/.codex/config.toml /tmp/config.toml.ok && printf "\n[kaputt\n" >> ~/.codex/config.toml && md5sum ~/.codex/config.toml > /tmp/config.toml.md5'
rc=0; out=$(ssh_run 'clawbook agenten schluessel STITCH_API_KEY --entfernen --json') || rc=$?
if [ "${rc}" != 1 ] || ! json_ok "${out}" 'not d["sync"]["ok"] and d["sync"]["agenten"]["codex"]["fehler"] and "MCP stitch entfernt" in d["sync"]["agenten"]["claude"]["aenderungen"]'; then
  fail "sync with a broken config.toml: expected ok=false and a Codex error: ${out}"
fi
ssh_run 'md5sum -c --quiet /tmp/config.toml.md5 && cp /tmp/config.toml.ok ~/.codex/config.toml && clawbook agenten sync >/dev/null' \
  || fail "sync changed a broken config.toml, or the sync after repairing it failed"
ssh_run '! grep -q stitch ~/.codex/config.toml ~/.copilot/mcp-config.json ~/.config/opencode/opencode.json ~/.gemini/config/mcp_config.json && ! claude mcp get stitch </dev/null >/dev/null 2>&1 && claude mcp get eigener </dev/null >/dev/null' \
  || fail "Stitch not removed after the key was removed, or own entries lost"
echo "agent equipment ok"

# RDP: Weston answers and XWayland provides display :0.
timeout 5 bash -c "exec 3<>/dev/tcp/127.0.0.1/${RDP_PORT}" \
  || fail "RDP port ${RDP_PORT} does not answer"
docker exec "${NAME}" pgrep -x weston >/dev/null || fail "weston is not running"
docker exec "${NAME}" bash -c \
  'for _ in $(seq 1 20); do DISPLAY=:0 xhost >/dev/null 2>&1 && exit 0; sleep 1; done; exit 1' \
  || fail "XWayland display :0 is not available"
echo "rdp ok"

# Browsers as student, without root and without internet (data: URLs):
# playwright-cli (skills, headless, on display :0), Playwright-MCP over
# stdio, and the Python Playwright of notebooklm (headless and on :0).
# All of them drive the Chromium of Debian (/usr/lib/chromium/chromium).
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e; d=$(mktemp -d); cd "$d"
  # "open" starts a background daemon: its output goes to a file (the ssh
  # channel must not stay open), and every exit closes all its browsers.
  trap '"'"'rc=$?; [ $rc = 0 ] || cat "$d/cli.log" 2>/dev/null
    timeout 30 playwright-cli close-all >/dev/null 2>&1; cd /; rm -rf "$d"; exit $rc'"'"' EXIT
  # The documented manual way; it must not fetch a browser.
  PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 timeout 120 playwright-cli install --skills >>"$d/cli.log" 2>&1
  test -f .claude/skills/playwright-cli/SKILL.md
  test "$PLAYWRIGHT_MCP_EXECUTABLE_PATH" = /usr/lib/chromium/chromium
  timeout 90 playwright-cli open "data:text/html,<title>cli-smoke</title>ok" >>"$d/cli.log" 2>&1 </dev/null
  timeout 30 playwright-cli eval document.title 2>>"$d/cli.log" | grep -q cli-smoke
  pgrep -u student -f "^/usr/lib/chromium/chromium .*--remote-debugging-pipe" >/dev/null
  timeout 30 playwright-cli close >>"$d/cli.log" 2>&1
  timeout 90 playwright-cli open --headed "data:text/html,<title>cli-headed</title>ok" >>"$d/cli.log" 2>&1 </dev/null
  timeout 30 playwright-cli eval document.title 2>>"$d/cli.log" | grep -q cli-headed
  timeout 30 playwright-cli close >>"$d/cli.log" 2>&1' || fail "playwright-cli could not open a page as student"
echo "playwright-cli ok"
# shellcheck disable=SC2016 # expands on the container side
# Twice: without a profile (--isolated), and exactly as the image enters the
# server into the agents (agenten.d/playwright.json: --user-data-dir with a
# profile per agent), on a profile folder that does not exist yet.
ssh_run 'cd "$(mktemp -d)" && timeout 240 python3 -' <<'PY' || fail "Playwright-MCP could not open a page"
import json, os, shutil, signal, subprocess, sys
entry = json.load(open("/usr/share/clawbook/agenten.d/playwright.json"))
entry_cmd = [entry["command"]] + [a.replace("{agent}", "smoke") for a in entry["args"]]
profile = "/home/student/.cache/ms-playwright-mcp/profile-smoke"
if "--user-data-dir" not in entry_cmd or profile not in entry_cmd:
    sys.exit(f"agenten.d/playwright.json no longer uses a profile per agent: {entry_cmd}")
shutil.rmtree(profile, ignore_errors=True)

def check(cmd, title):
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                         start_new_session=True)
    def call(i, method, params=None):
        p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": i, "method": method,
                                  "params": params or {}}) + "\n")
        p.stdin.flush()
        for line in p.stdout:
            m = json.loads(line)
            if m.get("id") == i:
                return m
        sys.exit(f"{cmd}: playwright-mcp ended early")
    try:
        call(1, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                               "clientInfo": {"name": "smoke", "version": "1"}})
        p.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        r = call(2, "tools/call", {"name": "browser_navigate",
                                   "arguments": {"url": f"data:text/html,<title>{title}</title>ok"}})
        if title not in json.dumps(r) or r.get("result", {}).get("isError"):
            sys.exit(f"{cmd}: " + json.dumps(r)[:600])
        # The browser must be the Chromium of Debian.
        if subprocess.run(["pgrep", "-u", "student", "-f", "^/usr/lib/chromium/chromium "],
                          stdout=subprocess.DEVNULL).returncode != 0:
            sys.exit(f"{cmd}: playwright-mcp does not run /usr/lib/chromium/chromium")
        call(3, "tools/call", {"name": "browser_close", "arguments": {}})
    finally:
        # Not ending on EOF is no failure: end the server and its Chromium.
        try:
            p.stdin.close()
            p.wait(timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            pass
        if p.poll() is None:
            os.killpg(p.pid, signal.SIGKILL)
            p.wait()

check(["playwright-mcp", "--headless", "--isolated"], "mcp-smoke")
check(entry_cmd, "mcp-profile-smoke")
if not os.path.isdir(os.path.join(profile, "Default")):
    sys.exit(f"playwright-mcp did not create its profile in {profile}")
shutil.rmtree(profile, ignore_errors=True)
PY
echo "playwright-mcp ok"
ssh_run 'timeout 120 /opt/uv-tools/notebooklm-py/bin/python -' <<'PY' || fail "notebooklm: Playwright cannot start Chromium"
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    for headless in (True, False):
        b = p.chromium.launch(headless=headless, executable_path="/usr/lib/chromium/chromium")
        page = b.new_page()
        page.goto("data:text/html,<title>nlm-smoke</title>ok")
        assert page.title() == "nlm-smoke"
        b.close()
PY
echo "notebooklm browser ok"

# NotebookLM login by clawbook, in its test mode (no network, Chromium on
# display :0). The test mode needs the root-owned marker file. A lock that
# points to a live foreign process of the student is stale (the process
# stays); the time limit without a login leaves the stored login alone;
# NotebookLM sending the browser back to the sign-in saves nothing and
# brings back the old profile (--neu); stand-in session cookies are
# detected and saved filtered (two old files kept, 0600, cookies made fit
# by notebooklm-fix-cookies) and classified locally.
NLM_DIR=.notebooklm/profiles/default
rc=0; out=$(ssh_run 'clawbook status --neu') || rc=$?
[ "${rc}" = 2 ] || fail "clawbook status --neu was not refused: ${out}"
docker exec "${NAME}" touch /run/clawbook-nlm-test || fail "could not create the test marker"
ssh_run "mkdir -p ~/${NLM_DIR}/browser_profile && echo '{\"cookies\": [], \"origins\": []}' > ~/${NLM_DIR}/storage_state.json" \
  || fail "could not prepare the NotebookLM profile"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'nohup sleep 600 </dev/null >/dev/null 2>&1 & echo $! > ~/nlm-sleep.pid' \
  || fail "could not start the foreign process"
ssh_run "ln -s \"\$(hostname)-\$(cat ~/nlm-sleep.pid)\" ~/${NLM_DIR}/browser_profile/SingletonLock && kill -0 \$(cat ~/nlm-sleep.pid)" \
  || fail "could not lock the NotebookLM profile to a foreign process"
rc=0; out=$(ssh_run 'CLAWBOOK_NLM_TEST=leer clawbook notebooklm anmelden --yes --zeitgrenze=4') || rc=$?
if [ "${rc}" != 1 ] || ! has 'TESTMODUS' || ! has 'veraltete Sperre ist entfernt' \
   || ! has 'Innerhalb von 4 Sekunden wurde keine Anmeldung erkannt'; then
  fail "clawbook notebooklm anmelden: time limit or foreign lock not handled: ${out}"
fi
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'kill -0 $(cat ~/nlm-sleep.pid) && kill $(cat ~/nlm-sleep.pid) && rm ~/nlm-sleep.pid' \
  || fail "clawbook notebooklm anmelden ended a foreign process behind the lock"
ssh_run "grep -qx '{\"cookies\": \[\], \"origins\": \[\]}' ~/${NLM_DIR}/storage_state.json && ! ls ~/${NLM_DIR}/storage_state.json.alt-* 2>/dev/null" \
  || fail "clawbook notebooklm anmelden changed the stored login after the time limit"
ssh_run "touch ~/${NLM_DIR}/browser_profile/clawbook-test-alt"
rc=0; out=$(ssh_run 'CLAWBOOK_NLM_TEST=umweg clawbook notebooklm anmelden --neu --zeitgrenze=5') || rc=$?
if [ "${rc}" != 1 ] || ! has 'NotebookLM ist noch nicht offen' || ! has 'NotebookLM ist nicht erschienen' \
   || ! has 'alte Browserprofil ist wiederhergestellt'; then
  fail "clawbook notebooklm anmelden: detour to the sign-in not handled: ${out}"
fi
ssh_run "grep -qx '{\"cookies\": \[\], \"origins\": \[\]}' ~/${NLM_DIR}/storage_state.json && test -f ~/${NLM_DIR}/browser_profile/clawbook-test-alt && ! ls -d ~/${NLM_DIR}/browser_profile.alt-* 2>/dev/null" \
  || fail "clawbook notebooklm anmelden changed the login or the profile after the detour"
ssh_run "cd ~/${NLM_DIR} && echo alt1 > storage_state.json.alt-20200101-000000 && echo alt2 > storage_state.json.alt-20200102-000000"
rc=0; out=$(ssh_run 'CLAWBOOK_NLM_TEST=cookies clawbook notebooklm anmelden --neu --zeitgrenze=60') || rc=$?
if [ "${rc}" != 0 ] || ! has 'Anmeldung erkannt' || ! has 'NotebookLM: angemeldet' \
   || ! has 'alte Browserprofil ist gelöscht'; then
  fail "clawbook notebooklm anmelden did not save the stand-in login: ${out}"
fi
ssh_run "/opt/uv-tools/notebooklm-py/bin/python - ~/${NLM_DIR}" <<'PY' || fail "NotebookLM login saved wrongly"
import glob, json, os, stat, sys
d = sys.argv[1]
state = json.load(open(os.path.join(d, "storage_state.json")))
have = {(c["name"], c["domain"]) for c in state["cookies"]}
need = {("SID", ".google.com"), ("__Secure-1PSIDTS", ".google.com"),
        ("OSID", "notebook.google.com"), ("OSID", "notebooklm.google.com")}
assert need <= have, have
assert not [c for c in state["cookies"] if "example.org" in c["domain"]], have
assert state["origins"] == [], state["origins"]
assert state.get("notebooklm", {}).get("account_route_cleared") is True, state.get("notebooklm")
assert stat.S_IMODE(os.stat(os.path.join(d, "storage_state.json")).st_mode) == 0o600
old = sorted(glob.glob(os.path.join(d, "storage_state.json.alt-*")))
assert len(old) == 2 and old[0].endswith("alt-20200102-000000"), old
assert json.load(open(old[1])) == {"cookies": [], "origins": []}, old
assert all(stat.S_IMODE(os.stat(o).st_mode) == 0o600 for o in old), old
assert not glob.glob(os.path.join(d, "*.bak")) and not glob.glob(os.path.join(d, "*.neu"))
assert not glob.glob(os.path.join(d, "browser_profile.alt-*"))
assert not os.path.exists(os.path.join(d, "browser_profile", "clawbook-test-alt"))
PY
out=$(ssh_run 'clawbook check --json') || fail "clawbook check --json failed"
json_ok "${out}" '[t.get("zustand") for t in d if t["name"] == "notebooklm-anmeldung"] == ["angemeldet"]' \
  || fail "clawbook check --json: saved NotebookLM login not seen as angemeldet: ${out}"
ssh_run "/opt/uv-tools/notebooklm-py/bin/python - ~/${NLM_DIR}/storage_state.json" <<'PY' || fail "could not edit the NotebookLM login"
import json, sys
p = sys.argv[1]
s = json.load(open(p))
s["cookies"] = [c for c in s["cookies"] if c["domain"] != "notebooklm.google.com"]
json.dump(s, open(p, "w"))
PY
out=$(ssh_run 'clawbook check --json') || fail "clawbook check --json failed"
json_ok "${out}" '[t.get("zustand") for t in d if t["name"] == "notebooklm-anmeldung"] == ["unvollstaendig"]' \
  || fail "clawbook check --json: unfixed NotebookLM login not seen as unvollstaendig: ${out}"
ssh_run 'rm -rf ~/.notebooklm'
docker exec "${NAME}" rm -f /run/clawbook-nlm-test
echo "notebooklm login ok"

# No browser from Playwright's own downloads (Chrome for Testing, headless
# shell, ffmpeg): neither in the image nor fetched by the tests above.
# shellcheck disable=SC2016 # expands on the container side
docker exec "${NAME}" sh -c 'test ! -e /opt/ms-playwright \
  && test -z "$(find / -xdev \( -path "*/ms-playwright/chrom*" -o -path "*/ms-playwright/ffmpeg*" \
       -o -name chrome-headless-shell \) -print -quit 2>/dev/null)" \
  && test -z "$(ls -d /home/student/.cache/ms-playwright/chrom* /home/student/.cache/ms-playwright/ffmpeg* 2>/dev/null)"' \
  || fail "a browser download of Playwright is in the image or was fetched by a test"
echo "no playwright browser download ok"

# Samba: share "student" is writable with the password the start shows.
smb_pw=$(docker exec "${NAME}" cat /home/student/.clawbook/samba-password)
grep -qF "Passwort ${smb_pw}" <<<"${logs}" \
  || fail "start script did not show the Samba password"
echo smoke > "${WORK}/smoke.txt"
smb //127.0.0.1/student -p "${SMB_PORT}" -U "student%${smb_pw}" -c 'put smoke.txt; ls smoke.txt' \
  || fail "Samba share not usable"
docker exec "${NAME}" test -f /home/student/smoke.txt \
  || fail "file written via Samba is missing in the home directory"
echo "samba ok"

# The way the Windows script starts the container under WSLC
# (CLAWBOOK_RUNTIME=wslc, CLAWBOOK_SAMBA=0), with a Samba password left in
# the home by an earlier start: the private key stays out of the log and
# the CLI hands it out; Samba does not run, its password is gone, and the
# container is healthy without port 445. No ports are published.
docker volume create "${WSLC_VOLUME}" >/dev/null
docker run --rm --entrypoint bash -v "${WSLC_VOLUME}:/h" "${IMAGE}" -c \
  'mkdir -p /h/.clawbook && echo old-password > /h/.clawbook/samba-password && chown -R 1000:1000 /h/.clawbook' \
  || fail "could not prepare the home of the WSLC-style container"
docker run -d --name "${WSLC_NAME}" -e CLAWBOOK_RUNTIME=wslc -e CLAWBOOK_SAMBA=0 \
  -v "${WSLC_VOLUME}:/home/student" "${IMAGE}" >/dev/null
wait_healthy "${WSLC_NAME}"
wslc_logs=$(docker logs "${WSLC_NAME}" 2>&1)
if grep -q "PRIVATE KEY" <<<"${wslc_logs}"; then
  wslc_fail "private SSH key in the container log although CLAWBOOK_RUNTIME=wslc"
fi
grep -qF "clawbook key show --private" <<<"${wslc_logs}" \
  || wslc_fail "start box under WSLC does not say where the key is"
grep -qF "Dateien (Samba)" <<<"${wslc_logs}" && wslc_fail "start box shows Samba although CLAWBOOK_SAMBA=0"
grep -q -- "^-----" <<<"${wslc_logs}" && wslc_fail "start box under WSLC has a rule line although no key is shown"
out=$(docker exec "${WSLC_NAME}" clawbook key show --private --json) \
  || wslc_fail "clawbook key show --private --json failed under WSLC settings"
docker exec -i "${WSLC_NAME}" python3 -c \
  'import json,sys; sys.exit(0 if "BEGIN OPENSSH PRIVATE KEY" in json.load(sys.stdin)["privat"] else 1)' <<<"${out}" \
  || wslc_fail "clawbook key show --private --json: no private key"
echo "no private key in the log (wslc) ok"
docker exec "${WSLC_NAME}" bash -c '! pgrep -x smbd >/dev/null \
  && ! (exec 3<>/dev/tcp/127.0.0.1/445) 2>/dev/null \
  && test ! -e /home/student/.clawbook/samba-password' \
  || wslc_fail "Samba runs or kept its password although CLAWBOOK_SAMBA=0"
out=$(svc_down "${WSLC_NAME}" smbd) \
  || wslc_fail "service smbd is not down although CLAWBOOK_SAMBA=0: ${out}"
out=$(docker exec "${WSLC_NAME}" clawbook status --json) \
  || wslc_fail "clawbook status --json failed with CLAWBOOK_SAMBA=0"
docker exec -i "${WSLC_NAME}" python3 -c \
  'import json,sys; d=json.load(sys.stdin)["dienste"]; sys.exit(0 if sorted(d) == ["sshd", "weston"] and all(d.values()) else 1)' <<<"${out}" \
  || wslc_fail "clawbook status --json with CLAWBOOK_SAMBA=0: ${out}"
out=$(docker exec "${WSLC_NAME}" clawbook status) || wslc_fail "clawbook status failed with CLAWBOOK_SAMBA=0"
grep -q "Dienst smbd: *abgeschaltet" <<<"${out}" \
  || wslc_fail "clawbook status does not show Samba as switched off: ${out}"
# A restart keeps it that way (the marker is written on every start).
docker restart "${WSLC_NAME}" >/dev/null
wait_healthy "${WSLC_NAME}"
docker exec "${WSLC_NAME}" bash -c '! pgrep -x smbd >/dev/null' \
  || wslc_fail "Samba runs after a restart although CLAWBOOK_SAMBA=0"
docker rm -f "${WSLC_NAME}" >/dev/null
docker volume rm "${WSLC_VOLUME}" >/dev/null
echo "samba off ok"

# Recreate the container from the same home: keys must survive.
docker rm -f "${NAME}" >/dev/null
run_container
wait_healthy
docker cp "${NAME}:/home/student/.ssh/id_ed25519" "${WORK}/key" >/dev/null
second=$(ssh-keygen -lf "${WORK}/key")
[ "${first}" = "${second}" ] || fail "SSH key changed after recreating the container"
ssh_run true || fail "SSH login failed after recreating the container"
# Stale Chromium profile locks (left by a former container) go at the start;
# a regular file of that name and links in other places stay.
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e
  for d in ~/.config/chromium ~/.notebooklm/profiles/default/browser_profile ~/.cache/ms-playwright-mcp/profile-claude ~/smoke-lock; do
    mkdir -p "$d"; ln -sfn "oldhost-4711" "$d/SingletonLock"; ln -sfn "12345" "$d/SingletonCookie"
    ln -sfn "/tmp/gone/SingletonSocket" "$d/SingletonSocket"
  done
  mkdir -p ~/.cache/ms-playwright-mcp/profile-codex && touch ~/.cache/ms-playwright-mcp/profile-codex/SingletonLock' \
  || fail "could not prepare stale profile locks"
# A deleted sample must not come back.
ssh_run 'rm -rf ~/source/samples' && docker restart "${NAME}" >/dev/null && wait_healthy
ssh_run 'test ! -e ~/source/samples' || fail "sample project was recreated after deletion"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'set -e
  for d in ~/.config/chromium ~/.notebooklm/profiles/default/browser_profile ~/.cache/ms-playwright-mcp/profile-claude; do
    for n in SingletonLock SingletonCookie SingletonSocket; do test ! -L "$d/$n"; done
  done
  test -f ~/.cache/ms-playwright-mcp/profile-codex/SingletonLock && test -L ~/smoke-lock/SingletonLock
  rm -rf ~/smoke-lock ~/.cache/ms-playwright-mcp/profile-codex/SingletonLock' \
  || fail "stale Chromium profile locks were not removed at the start (or too much was)"
echo "recreate ok"

# clawbook key new: new key pair, the new key logs in, the old one no longer.
cp "${WORK}/key" "${WORK}/oldkey"
ssh_run 'clawbook key new --yes --json' >/dev/null || fail "clawbook key new --yes failed"
docker cp "${NAME}:/home/student/.ssh/id_ed25519" "${WORK}/key" >/dev/null
[ "$(ssh-keygen -lf "${WORK}/key")" != "${second}" ] || fail "clawbook key new kept the old key"
ssh_run true || fail "SSH login with the new key failed"
ssh -i "${WORK}/oldkey" -p "${SSH_PORT}" -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o LogLevel=ERROR \
    student@127.0.0.1 true 2>/dev/null && fail "old key still logs in after clawbook key new"
echo "key new ok"

# --- Update offer at the start ------------------------------------------------
# A package asks for it with a file in /usr/share/clawbook/update-beim-start.d
# that names the packages to watch. Without such a file nothing happens.
out=$(ssh_run 'clawbook pakete aktualisieren --pruefen --json') \
  || fail "clawbook pakete aktualisieren --pruefen failed: ${out}"
json_ok "${out}" 'not d["geprueft"]' || fail "update check ran although no package asks for it: ${out}"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'test ! -e ~/.clawbook/update-beim-start.json && test -z "$(ls ~/.clawbook/apt/lists/*_Packages* 2>/dev/null)"' \
  || fail "update check left a stamp or package lists although no package asks for it"
# Stand-ins: the package smoke-attrappe 1.0 is installed (as a dependency),
# a local source offers 2.0, and the file names it (plus lines to skip).
docker exec -i "${NAME}" bash -s <<'SH' || fail "could not prepare the stand-in package for the update offer"
set -e
w=/tmp/smoke-update; rm -rf "$w"; mkdir -p "$w/repo"
for v in 1.0 2.0; do
  d="$w/pkg-$v"; mkdir -p "$d/DEBIAN" "$d/usr/share/smoke-attrappe"
  printf 'Package: smoke-attrappe\nVersion: %s\nArchitecture: all\nMaintainer: smoke <smoke@localhost>\nDescription: stand-in for the update offer\n' "$v" > "$d/DEBIAN/control"
  echo "$v" > "$d/usr/share/smoke-attrappe/version"
  dpkg-deb --build --root-owner-group "$d" "$w/smoke-attrappe_${v}_all.deb" >/dev/null
done
dpkg -i "$w/smoke-attrappe_1.0_all.deb" >/dev/null
apt-mark auto smoke-attrappe >/dev/null
cp "$w/smoke-attrappe_2.0_all.deb" "$w/repo/"
cd "$w/repo"
{ dpkg-deb -f smoke-attrappe_2.0_all.deb
  echo "Filename: ./smoke-attrappe_2.0_all.deb"
  echo "Size: $(stat -c %s smoke-attrappe_2.0_all.deb)"
  echo "SHA256: $(sha256sum smoke-attrappe_2.0_all.deb | cut -d' ' -f1)"
  echo; } > Packages
chmod -R a+rX "$w"
echo "deb [trusted=yes] file:$w/repo ./" > /etc/apt/sources.list.d/smoke-attrappe.list
mkdir -p /usr/share/clawbook/update-beim-start.d
printf '# stand-in of the smoke test\nsmoke-attrappe\nnicht-installiert\n../boese\n-o\n' \
  > /usr/share/clawbook/update-beim-start.d/clawbook-smoke-attrappe
echo smoke-attrappe > /usr/share/clawbook/update-beim-start.d/clawbook-smoke-attrappe.dpkg-new
SH
# The package lists do not know the new version yet: the login offers
# nothing, but starts the daily refresh in the background - only for the
# source clawbook-apt (no list of Debian, none of the local source).
out=$(ssh_tty '2\n0\nexit\n')
if ! has 'clawbook - Menü' || has 'neue Version'; then
  fail "update offer shown although the package lists know no new version: ${out}"
fi
stamp_ok=""
for _ in $(seq 1 40); do
  out=$(ssh_run 'cat ~/.clawbook/update-beim-start.json' 2>/dev/null) || true
  if json_ok "${out}" 'd["erfolg"] > 0' 2>/dev/null; then stamp_ok=1; break; fi
  sleep 1
done
[ -n "${stamp_ok}" ] || fail "the login did not refresh the package lists of clawbook-apt in the background: ${out}"
# shellcheck disable=SC2016 # expands on the container side
ssh_run 'cd ~/.clawbook/apt/lists && ls ./*clawbook-apt*_Packages* >/dev/null && test -z "$(ls ./*_Packages* | grep -v clawbook-apt)" && test "$(stat -c %U ~/.clawbook/update-beim-start.json)" = student' \
  || fail "the background refresh fetched other lists than those of clawbook-apt, or the stamp is not the student's"
out=$(ssh_run 'clawbook pakete aktualisieren --pruefen --json; clawbook pakete aktualisieren --pruefen | wc -c')
json_ok "$(sed '$d' <<<"${out}")" 'not d["geprueft"]' && [ "$(tail -n 1 <<<"${out}")" = 0 ] \
  || fail "update check ran twice in a row, or printed something: ${out}"
# Now the lists know version 2.0 (as after a refresh): the login offers it.
# "n" changes nothing and names the command for later.
docker exec "${NAME}" apt-get update -qq -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/smoke-attrappe.list \
  -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0 >/dev/null \
  || fail "could not read the local package source"
out=$(ssh_tty '2\nn\n0\nexit\n')
if ! has 'Für Smoke Attrappe gibt es eine neue Version\. Jetzt aktualisieren\? \[j/N\]' \
   || ! has 'clawbook pakete aktualisieren' || ! has 'clawbook - Menü'; then
  fail "update offer missing at the login, or no menu after it: ${out}"
fi
[ "$(docker exec "${NAME}" cat /usr/share/smoke-attrappe/version)" = 1.0 ] \
  || fail "update installed although the offer was declined"
# Without a terminal the command needs --yes.
rc=0; out=$(ssh_run 'clawbook pakete aktualisieren --json 2>/dev/null') || rc=$?
if [ "${rc}" != 2 ] || ! json_ok "${out}" '"--yes" in d["fehler"]'; then
  fail "clawbook pakete aktualisieren without terminal and --yes did not refuse: ${out}"
fi
# "j" installs it (apt update, upgrade of this package only); the package
# stays marked as a dependency.
out=$(TTY_TIMEOUT=600 ssh_tty '2\nj\n0\nexit\n')
if ! has 'Smoke Attrappe ist jetzt aktuell' || ! has 'clawbook - Menü'; then
  fail "update offer: accepting did not update the package: ${out}"
fi
docker exec "${NAME}" bash -c 'test "$(cat /usr/share/smoke-attrappe/version)" = 2.0 && apt-mark showauto smoke-attrappe | grep -qx smoke-attrappe' \
  || fail "update offer: version 2.0 not installed, or the package lost its mark as a dependency"
out=$(ssh_tty '2\n0\nexit\n')
has 'neue Version' && fail "update offer shown again after the update: ${out}"
out=$(ssh_run 'clawbook pakete aktualisieren') || fail "clawbook pakete aktualisieren failed when current: ${out}"
has 'Alles aktuell: Smoke Attrappe' || fail "clawbook pakete aktualisieren: expected nothing to do: ${out}"
# The same by command: back to 1.0, then --yes --json.
docker exec "${NAME}" bash -c 'dpkg -i /tmp/smoke-update/smoke-attrappe_1.0_all.deb >/dev/null 2>&1'
out=$(ssh_run 'clawbook pakete aktualisieren --yes --json 2>/tmp/update.log') \
  || { ssh_run 'tail -n 30 /tmp/update.log' || true; fail "clawbook pakete aktualisieren --yes failed: ${out}"; }
json_ok "${out}" 'd["aktualisiert"] == ["smoke-attrappe"] and [(p["name"], p["installiert"], p["verfuegbar"], p["titel"]) for p in d["pakete"]] == [("smoke-attrappe", "1.0", "2.0", "Smoke Attrappe")]' \
  || fail "clawbook pakete aktualisieren --yes --json: unexpected result: ${out}"
[ "$(docker exec "${NAME}" cat /usr/share/smoke-attrappe/version)" = 2.0 ] \
  || fail "clawbook pakete aktualisieren --yes did not install version 2.0"
docker exec "${NAME}" bash -c 'dpkg --purge smoke-attrappe >/dev/null \
  && rm -rf /tmp/smoke-update /etc/apt/sources.list.d/smoke-attrappe.list /usr/share/clawbook/update-beim-start.d \
       /home/student/.clawbook/update-beim-start.json /tmp/update.log \
  && find /home/student/.clawbook/apt/lists -maxdepth 1 -type f -name "*smoke-update*" -delete' \
  || fail "could not remove the stand-in package of the update offer"
echo "update offer ok"

# --- Technology packages and courses (clawbook-apt) ------------------------
docker exec "${NAME}" bash -c 'test -s /usr/share/keyrings/clawbook-apt.gpg \
  && grep -q "^URIs: https://schlingensiepen.github.io/clawbook-apt" /etc/apt/sources.list.d/clawbook.sources \
  && grep -q "^Signed-By: /usr/share/keyrings/clawbook-apt.gpg" /etc/apt/sources.list.d/clawbook.sources' \
  || fail "package source clawbook-apt or its key missing in the image"
docker exec "${NAME}" bash -c 'apt-config dump | grep -q "Dir::Cache::archives \"/home/student/.clawbook/apt/archives/\"" \
  && test "$(stat -c %U /home/student/.clawbook/apt/archives/partial)" = _apt' \
  || fail "apt cache is not in the home volume"
out=$(ssh_run 'clawbook pakete katalog --json') || fail "clawbook pakete katalog --json failed: ${out}"
json_ok "${out}" 'd["aktualisiert"] and len(d["pakete"]) >= 15 and {"kurs-inf", "kurs-swe", "kurs-iot"} <= {p["name"] for p in d["pakete"] if p["art"] == "kurs"} and not any(p["installiert"] for p in d["pakete"])' \
  || fail "catalog does not show the 15 packages of clawbook-apt: ${out}"
# "clawbook pakete" on a terminal opens the menu (courses first); Enter leaves.
out=$(ssh_tty '\n' 'clawbook pakete; echo "rc=$?"')
if ! has 'Pakete und Kurse - Kurse' || ! has 'kurs-inf' || ! has 'Technikpakete einzeln' \
   || ! has 'Doku anzeigen' || ! has 'rc=0'; then
  fail "clawbook pakete did not open the package menu: ${out}"
fi
# A restore that was killed (hard stop) leaves "laeuft" with its process
# number behind. Neither a number without a process, nor one that now
# belongs to another program (1 = init), nor one of a clawbook that does
# something else may count as a running restore: status reports the
# failure, and the package menu shows no "läuft noch".
# (as root: ~/.clawbook belongs to root, the file to student)
docker exec "${NAME}" bash -c 'cd /home/student/.clawbook && { [ ! -e restore.json ] || cp -p restore.json restore.json.smoke; }' \
  || fail "could not keep the restore state"
docker exec -d -u student "${NAME}" bash -c 'exec -a clawbook sleep 300'
other_clawbook=""
for _ in $(seq 1 10); do
  other_clawbook=$(docker exec "${NAME}" pgrep -u student -f '^clawbook 300$' | head -n 1) || true
  [ -n "${other_clawbook}" ] && break
  sleep 1
done
[ -n "${other_clawbook}" ] || fail "could not start a stand-in process named clawbook"
for stale_pid in 2147483646 1 "${other_clawbook}"; do
  docker exec "${NAME}" bash -c "cd /home/student/.clawbook && printf '%s' '{\"zustand\": \"laeuft\", \"pakete\": [\"kurs-inf\"], \"pid\": ${stale_pid}}' > restore.json && chown student:student restore.json" \
    || fail "could not prepare a stale restore mark"
  out=$(ssh_run 'clawbook status --json') || fail "clawbook status --json failed with a stale restore mark"
  json_ok "${out}" 'd["wiederherstellung"] == "fehler" and "abgebrochen" in d["wiederherstellung_details"]["meldung"]' \
    || fail "stale restore mark (pid ${stale_pid}) counts as running: ${out}"
  out=$(ssh_tty '\n' 'clawbook pakete; echo "rc=$?"')
  if ! has 'Pakete und Kurse - Kurse' || ! has 'rc=0' || has 'Wiederherstellung nach dem neuen Image läuft noch'; then
    fail "package menu reports a running restore for a stale mark (pid ${stale_pid}): ${out}"
  fi
done
docker exec "${NAME}" kill "${other_clawbook}" || true
docker exec "${NAME}" bash -c 'cd /home/student/.clawbook && rm -f restore.json && { [ ! -e restore.json.smoke ] || mv restore.json.smoke restore.json; }' \
  || fail "could not remove the stale restore mark"
out=$(ssh_run 'clawbook status --json')
json_ok "${out}" 'd["wiederherstellung_details"]["zustand"] == "keine"' \
  || fail "restore state not clean after the stale mark test: ${out}"
echo "stale restore mark ok"
# Documentation of a package not yet installed: only the online address.
out=$(ssh_run 'clawbook pakete info kurs-inf --json') || fail "clawbook pakete info kurs-inf --json failed: ${out}"
json_ok "${out}" 'd["paket"] == "kurs-inf" and d["pfad"] is None and d["url"] == "https://github.com/schlingensiepen/clawbook-apt/blob/main/packages/kurs-inf/README.md"' \
  || fail "clawbook pakete info before install: unexpected result: ${out}"
rc=0; out=$(ssh_run 'clawbook pakete info clawbook-gibtsnicht --json') || rc=$?
[ "${rc}" -ne 0 ] || fail "clawbook pakete info accepted an unknown package: ${out}"
echo "catalog ok"
start=$(date +%s)
out=$(ssh_run 'clawbook pakete add kurs-inf --yes --json 2>/tmp/add.log') \
  || { ssh_run 'tail -n 30 /tmp/add.log' || true; fail "clawbook pakete add kurs-inf failed: ${out}"; }
json_ok "${out}" 'd["installiert"] == ["kurs-inf"] and d["vorladen"] is None' \
  || fail "clawbook pakete add kurs-inf: unexpected result: ${out}"
echo "kurs-inf installed in $(( $(date +%s) - start ))s"
ssh_run 'java -version 2>&1 | grep -q "25\." && mvn -v >/dev/null && gradle --version >/dev/null \
  && spring --version && sqlite3 --version >/dev/null && http --version >/dev/null \
  && xh --version >/dev/null && hurl --version >/dev/null' >/dev/null \
  || fail "kurs-inf: Java, Spring, SQLite or the web API tools missing"
# The packages bring their user documentation; "pakete info" shows it.
out=$(ssh_run 'clawbook pakete info clawbook-java --json')
json_ok "${out}" 'd["pfad"] == "/usr/share/doc/clawbook-java/README.md" and d["url"].endswith("/packages/clawbook-java/README.md")' \
  || fail "clawbook pakete info clawbook-java: README missing in the package: ${out}"
out=$(ssh_run 'clawbook pakete info kurs-inf') || fail "clawbook pakete info kurs-inf failed"
grep -q 'Ingenieurinformatik' <<<"${out}" \
  || fail "clawbook pakete info kurs-inf does not show the README"
out=$(ssh_run 'clawbook kurse --json')
json_ok "${out}" 'd["kurse"] == [{"kennung": "kurs-inf", "titel": "Ingenieurinformatik", "version": d["kurse"][0]["version"]}]' \
  || fail "clawbook kurse --json: kurs-inf missing: ${out}"
out=$(ssh_run 'clawbook kurs vscode kurs-inf --json') || fail "clawbook kurs vscode kurs-inf failed"
json_ok "${out}" 'd["format"] == 1 and d["kennung"] == "kurs-inf" and {"vscjava.vscode-java-pack", "vmware.vscode-boot-dev-pack", "zknpr.sqlite-explorer", "humao.rest-client"} <= set(d["container"]["erweiterungen"]) and "ms-vscode-remote.remote-ssh" in d["windows"]["erweiterungen"] and d["einstellungen"]["update.mode"] == "none"' \
  || fail "clawbook kurs vscode kurs-inf: Java/Spring extensions missing: ${out}"
out=$(ssh_run 'clawbook kurs vscode clawbook --json')
json_ok "${out}" 'd["kennung"] == "clawbook" and "vscjava.vscode-java-pack" in d["container"]["erweiterungen"]' \
  || fail "clawbook kurs vscode clawbook: extensions of the technology packages missing"
out=$(ssh_run 'cat ~/.clawbook/stand.json')
json_ok "${out}" 'd["kurse"] == ["kurs-inf"] and {p["name"]: p["manuell"] for p in d["pakete"]}.get("kurs-inf") is True and {p["name"]: p["manuell"] for p in d["pakete"]}.get("clawbook-java") is False' \
  || fail "stand.json not updated after pakete add: ${out}"
out=$(ssh_run 'clawbook status --json')
json_ok "${out}" 'd["paket_cache"]["bytes"] > 50 * 1024 * 1024 and "wiederherstellung" not in d' \
  || fail "apt cache in the home volume is (nearly) empty: ${out}"
echo "packages ok"

# New image (simulated): recreate the container with the same home. The
# restore runs in the background and must not delay SSH.
wait_restore() {
  # prints "clawbook status --json" once the restore has ended
  local st=""
  for _ in $(seq 1 180); do
    st=$(docker exec "${NAME}" clawbook status --json 2>/dev/null) || true
    if json_ok "${st}" 'd.get("wiederherstellung") in ("fertig", "fehler")' 2>/dev/null; then
      printf '%s' "${st}"
      return 0
    fi
    sleep 5
  done
  printf '%s' "${st}"
  return 1
}
restore_ok() {
  # $1 = what is tested; the last restore must be "fertig" and kurs-inf back
  local st
  st=$(wait_restore) || fail "$1: restore did not finish: ${st}"
  json_ok "${st}" 'd["wiederherstellung"] == "fertig"' \
    || { docker exec "${NAME}" tail -n 40 /home/student/.clawbook/restore.log || true
         fail "$1: restore failed: ${st}"; }
  docker exec -u student "${NAME}" bash -lc 'java -version 2>&1 | grep -q "25\." && spring --version >/dev/null && sqlite3 --version >/dev/null && test -d /usr/share/clawbook/kurse/kurs-inf' \
    || fail "$1: kurs-inf not back after the restore"
}
debs() {
  docker run --rm --entrypoint bash -v "${VOLUME}:/h" "${IMAGE}" -c 'ls /h/.clawbook/apt/archives/*.deb | sort'
}
cache_before=$(debs)

# 1. Online: everything comes from the apt cache (no new .deb in the cache).
docker rm -f "${NAME}" >/dev/null
run_container
wait_healthy
ssh_run true || fail "SSH login failed while the restore runs"
out=$(docker exec "${NAME}" clawbook status --json)
json_ok "${out}" 'd["wiederherstellung"] in ("läuft", "fertig") and d["wiederherstellung_details"]["pakete"] == ["kurs-inf"]' \
  || fail "restore was not started after recreating the container: ${out}"
LC_ALL=C grep -q '[^[:print:][:space:]]' <<<"${out}" && fail "clawbook status --json is not ASCII-only"
restore_ok "restore online"
[ "$(debs)" = "${cache_before}" ] || fail "restore downloaded packages again instead of using the apt cache"
echo "restore (apt cache) ok"

# 2. docker restart after a finished restore: nothing to do, no restart loop.
docker restart "${NAME}" >/dev/null
wait_healthy
# The service ends after the agent sync and must then stay down (at least
# three seconds; a service in a restart loop never gets that far).
out=$(svc_down "${NAME}" clawbook-restore 3 120) \
  || fail "service clawbook-restore does not end or restarts in a loop: ${out}"
out=$(docker exec "${NAME}" clawbook status --json)
json_ok "${out}" '"wiederherstellung" not in d and d["wiederherstellung_details"]["zustand"] == "keine"' \
  || fail "restore runs again after docker restart: ${out}"
echo "restart ok"

# 3. Without any network, package lists present.
docker rm -f "${NAME}" >/dev/null
docker run -d --name "${NAME}" --network none -v "${VOLUME}:/home/student" "${IMAGE}" >/dev/null
wait_healthy
restore_ok "restore offline"
echo "restore (offline) ok"
# Update offer without a network: the check is short and prints nothing, and
# the command reports the missing connection instead of hanging.
docker exec "${NAME}" bash -c 'mkdir -p /usr/share/clawbook/update-beim-start.d && echo kurs-inf > /usr/share/clawbook/update-beim-start.d/kurs-inf && rm -f /home/student/.clawbook/update-beim-start.json'
start=$(date +%s)
out=$(docker exec -u student "${NAME}" clawbook pakete aktualisieren --pruefen 2>&1)   || fail "update check without a network failed: ${out}"
[ -z "${out}" ] || fail "update check without a network printed something: ${out}"
[ $(( $(date +%s) - start )) -le 40 ] || fail "update check without a network took too long"
out=$(docker exec "${NAME}" cat /home/student/.clawbook/update-beim-start.json)
json_ok "${out}" 'd["versucht"] > 0 and d["erfolg"] == 0' || fail "update check without a network: unexpected stamp: ${out}"
out=$(docker exec -u student "${NAME}" clawbook pakete aktualisieren 2>&1)   || fail "clawbook pakete aktualisieren without a network failed: ${out}"
if ! has 'Warnung: ' || ! has 'Alles aktuell: Inf'; then
  fail "clawbook pakete aktualisieren without a network: expected a warning and nothing to do: ${out}"
fi
docker exec "${NAME}" rm -rf /usr/share/clawbook/update-beim-start.d /home/student/.clawbook/update-beim-start.json
echo "update offer (offline) ok"

# 4. Without network AND without package lists, stand.json in format 1
#    (as written by images before interface 2): straight from the .deb files.
docker rm -f "${NAME}" >/dev/null
docker run --rm --entrypoint bash -v "${VOLUME}:/h" "${IMAGE}" -c '
  find /h/.clawbook/apt/lists -maxdepth 1 -type f -delete
  cat > /h/.clawbook/stand.json <<JSON
{"format": 1, "schnittstelle": 1, "kennung": "clawbook",
 "pakete": [{"name": "kurs-inf", "version": "0.8.0-1", "art": "kurs"}],
 "vscode": {"container": {"erweiterungen": []}}}
JSON
  chown 1000:1000 /h/.clawbook/stand.json'
docker run -d --name "${NAME}" --network none -v "${VOLUME}:/home/student" "${IMAGE}" >/dev/null
wait_healthy
restore_ok "restore offline without package lists (stand format 1)"
out=$(docker exec "${NAME}" cat /home/student/.clawbook/stand.json)
json_ok "${out}" 'd["format"] == 2 and d["kurse"] == ["kurs-inf"] and {p["name"]: p["manuell"] for p in d["pakete"]}.get("clawbook-java") is False' \
  || fail "stand.json after restore from format 1: ${out}"
echo "restore (format 1, no lists) ok"

# Removing the course takes its technology packages, nothing else.
before=$(docker exec "${NAME}" dpkg-query -W -f='${Package}\n' | sort)
out=$(docker exec -u student "${NAME}" clawbook pakete remove kurs-inf --yes --json 2>/dev/null) \
  || fail "clawbook pakete remove kurs-inf failed: ${out}"
json_ok "${out}" 'd["entfernt"] == ["kurs-inf"]' || fail "pakete remove: unexpected result: ${out}"
docker exec -u student "${NAME}" bash -c '! command -v spring && ! dpkg -l clawbook-java 2>/dev/null | grep -q ^ii' >/dev/null \
  || fail "pakete remove left the technology packages of kurs-inf behind"
after=$(docker exec "${NAME}" dpkg-query -W -f='${Package}\n' | sort)
gone=$(comm -23 <(echo "${before}") <(echo "${after}"))
image_pkgs=$(docker run --rm --entrypoint dpkg-query "${IMAGE}" -W -f='${Package}\n' | sort)
lost=$(comm -12 <(echo "${gone}") <(echo "${image_pkgs}"))
[ -z "${lost}" ] || fail "pakete remove removed packages of the image: ${lost}"
out=$(docker exec -u student "${NAME}" clawbook kurse --json)
json_ok "${out}" 'd == {"kurse": []}' || fail "kurs-inf still listed after remove"
echo "remove ok"

echo "Smoke test passed."
