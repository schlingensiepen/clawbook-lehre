#!/bin/bash
# Compares the pinned versions in deploy/versions.env with the newest
# releases and prints a Markdown table. Exit code is always 0: the report
# informs, raising a version is a deliberate change.
#
#   deploy/check-versions.sh [path/to/versions.env]

set -uo pipefail

FILE=${1:-deploy/versions.env}

# shellcheck source=/dev/null
. "${FILE}"

npm_latest()  { npm view "$1" version 2>/dev/null; }
pypi_latest() { curl -fsSL "https://pypi.org/pypi/$1/json" | jq -r .info.version; }
# GitHub API with the token of the workflow (GH_TOKEN or GITHUB_TOKEN) when
# there is one: without it the shared runners soon hit the rate limit and
# the report says "nicht ermittelbar".
gh_latest() {
  local auth=()
  if [ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]; then
    auth=(-H "Authorization: Bearer ${GH_TOKEN:-${GITHUB_TOKEN:-}}")
  fi
  curl -fsSL "${auth[@]}" -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$1/releases/latest" | jq -r .tag_name | sed 's/^v//'
}
node22_latest() {
  curl -fsSL https://nodejs.org/dist/index.json \
    | jq -r '[.[] | select(.version | startswith("v22."))][0].version' | sed 's/^v//'
}

# SHA-256 of the release archive (linux x86_64) of a newer uv or gh, so the
# report names the value that goes into versions.env with the version.
uv_sha() {
  curl -fsSL "https://github.com/astral-sh/uv/releases/download/$1/uv-x86_64-unknown-linux-gnu.tar.gz.sha256" \
    | awk '{print $1; exit}'
}
gh_sha() {
  curl -fsSL "https://github.com/cli/cli/releases/download/v$1/gh_$1_checksums.txt" \
    | awk -v f="gh_$1_linux_amd64.tar.gz" '{ sub(/^\*/, "", $2) } $2 == f {print $1; exit}'
}

echo "| Werkzeug | festgelegt | neueste | Hinweis |"
echo "|---|---|---|---|"

# row <name> <pinned> <latest> [<checksum variable>]
row() {
  local name=$1 pinned=$2 latest=$3 note="" sum=""
  if [ -z "${latest}" ] || [ "${latest}" = null ]; then
    note="nicht ermittelbar"
  elif [ "${latest}" != "${pinned}" ]; then
    note="**neuer verfügbar**"
    if [ -n "${4:-}" ]; then
      case "$4" in
        UV_SHA256) sum=$(uv_sha "${latest}" 2>/dev/null || true) ;;
        GH_SHA256) sum=$(gh_sha "${latest}" 2>/dev/null || true) ;;
      esac
      # Only a SHA-256 goes into the report (not, say, the first word of an
      # error page).
      [[ "${sum}" =~ ^[0-9a-fA-F]{64}$ ]] || sum=""
      note="${note}; dazu \`$4=${sum:-nicht ermittelbar}\`"
    fi
  fi
  echo "| ${name} | ${pinned} | ${latest} | ${note} |"
}

row "s6-overlay"     "${S6_OVERLAY_VERSION}"     "$(gh_latest just-containers/s6-overlay)"
row "Node.js 22"     "${NODE_VERSION}"           "$(node22_latest)"
row "uv"             "${UV_VERSION}"             "$(gh_latest astral-sh/uv)" UV_SHA256
row "GitHub CLI"     "${GH_VERSION}"             "$(gh_latest cli/cli)" GH_SHA256
row "Claude Code"    "${CLAUDE_CODE_VERSION}"    "$(npm_latest @anthropic-ai/claude-code)"
row "Codex"          "${CODEX_VERSION}"          "$(npm_latest @openai/codex)"
row "Copilot CLI"    "${COPILOT_VERSION}"        "$(npm_latest @github/copilot)"
row "OpenCode"       "${OPENCODE_VERSION}"       "$(npm_latest opencode-ai)"
row "Playwright"     "${PLAYWRIGHT_VERSION}"     "$(npm_latest playwright)"
row "Playwright CLI" "${PLAYWRIGHT_CLI_VERSION}" "$(npm_latest @playwright/cli)"
row "Playwright MCP" "${PLAYWRIGHT_MCP_VERSION}" "$(npm_latest @playwright/mcp)"
row "Wiki.js MCP"    "${WIKIJS_MCP_VERSION}"     "$(npm_latest @cahaseler/wikijs-mcp)"
row "Graphify"       "${GRAPHIFY_VERSION}"       "$(pypi_latest graphifyy)"
row "notebooklm-py"  "${NOTEBOOKLM_VERSION}"     "$(pypi_latest notebooklm-py)"
row "Playwright (Python)" "${PLAYWRIGHT_PYTHON_VERSION}" "$(pypi_latest playwright)"

exit 0
