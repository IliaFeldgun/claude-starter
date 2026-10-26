#!/usr/bin/env bash
set -euo pipefail
COMPOSE_PROJECT_NAME=claude
export CLAUDE_WORKSPACE="$PWD"
# Mount (and chdir to) a path named after the launch directory, so cwd and the
# statusbar reflect the project instead of a fixed mount point.
export CLAUDE_MOUNT="/WORKSPACE/$(basename "$PWD")"
# The container's home dir (the claude-data volume mount point).
CONTAINER_HOME=/home/ubuntu

# Which agent CLI this invocation drives. The installed `cursor` stub passes
# --as-cursor; everything else (mounts, tokens, entrypoint, image) is shared.
agent=claude
case "${CLAUDE_STARTER_AGENT:-}" in cursor) agent=cursor ;; esac

die() { echo "$agent: $*" >&2; exit 1; }

usage() {
  if [[ $agent == cursor ]]; then
    cat >&2 <<'EOF'
cursor — run Cursor Agent in the claude-starter container (wrapper around docker compose).

Usage: cursor [wrapper flags] [args passed to cursor-agent]
EOF
  else
    cat >&2 <<'EOF'
claude — run Claude Code in its container (wrapper around docker compose).

Usage: claude [wrapper flags] [args passed to Claude Code]
EOF
  fi
  cat >&2 <<'EOF'

Wrapper flags (consumed here, never reach the container):
  -h, --help          Show this help and exit (does not start the container).
  --update            Rebuild the image (build --pull --no-cache) before running.
  --gh-token SLOT[:TOKEN]
                      Store a GitHub token for SLOT (pr|issue|deploy|ro). Omit
                      TOKEN (or use '-') to enter it hidden / read it from a pipe.
  --gh-token-rotate   Prompt for a fresh token for every slot in turn.
  --pr | --issue | --deploy | --ro
                      Pick the GitHub token slot for this run (default: ro).
  --screenshots PATH  Mount host PATH at /SCREENSHOTS in the container (optional;
                      created on the host if missing).
  --also-mount PATH   Also mount host PATH at /WORKSPACE/<basename> in the
                      container (in addition to the project dir). Repeatable.
  --nvim, --nvim-dev  Open Neovim on the project instead of the agent.
  --nvim-home         Open Neovim in the container home dir.
  --bash, --bash-dev  Open a bash shell in the container, in the project dir.
  --bash-home         Open a bash shell in the container home dir.
  --claude-help       Show Claude Code's own --help (from inside the container).
  --cursor-help       Show cursor-agent's own --help (from inside the container).
  --compose-dir PATH  Where docker-compose.yaml lives (the installed stub sets
                      this automatically).
EOF
  if [[ $agent == cursor ]]; then
    cat >&2 <<'EOF'

Anything not listed above is forwarded to cursor-agent inside the container,
e.g.: cursor -p "Review src/app.ts for bugs" --model gpt-5
For cursor-agent's own --help, run: cursor --cursor-help.
EOF
  else
    cat >&2 <<'EOF'

Anything not listed above is forwarded to the Claude Code CLI inside the
container. For Claude Code's own --help, run: claude --claude-help.
EOF
  fi
}

# Where this repo (with docker-compose.yaml) lives. install.sh bakes the path
# into the generated stub via --compose-dir; fall back to resolving our own
# location so running main.sh directly still works.
COMPOSE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)

update=0
slot=ro
register_spec=""
rotate=0
screenshots=""
also_mounts=()
cmd=()
args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    # Hidden: set by the generated stubs to pick which CLI the container runs.
    --as-cursor) agent=cursor ;;
    --as-claude) agent=claude ;;
    --compose-dir) shift; [[ $# -gt 0 ]] || die "--compose-dir needs a path"; COMPOSE_DIR="$1" ;;
    --compose-dir=*) COMPOSE_DIR="${1#*=}" ;;
    --update) update=1 ;;
    --gh-token) shift; [[ $# -gt 0 ]] || die "--gh-token needs SLOT[:TOKEN]"; register_spec="$1" ;;
    --gh-token=*) register_spec="${1#*=}" ;;
    --gh-token-rotate) rotate=1 ;;
    --screenshots) shift; [[ $# -gt 0 ]] || die "--screenshots needs a path"; screenshots="$1" ;;
    --screenshots=*) screenshots="${1#*=}" ;;
    --also-mount) shift; [[ $# -gt 0 ]] || die "--also-mount needs a path"; also_mounts+=("$1") ;;
    --also-mount=*) also_mounts+=("${1#*=}") ;;
    --pr) slot=pr ;;
    --issue) slot=issue ;;
    --deploy) slot=deploy ;;
    --ro) slot=ro ;;
    --nvim|--nvim-dev) cmd=(-w "$CLAUDE_MOUNT" claude nvim) ;;
    --nvim-home) cmd=(-w "$CONTAINER_HOME" claude nvim) ;;
    --bash|--bash-dev) cmd=(-w "$CLAUDE_MOUNT" claude bash) ;;
    --bash-home) cmd=(-w "$CONTAINER_HOME" claude bash) ;;
    # Page Claude Code's help with bat. bat reads a temp file (not a pipe) so the
    # pager's keyboard input stays on the terminal — piping breaks arrow keys.
    --claude-help) cmd=(claude bash -c 'claude --help >/tmp/claude-help.txt 2>&1; bat --paging=always -l txt /tmp/claude-help.txt') ;;
    --cursor-help) cmd=(claude bash -c 'cursor-agent --help >/tmp/cursor-help.txt 2>&1; bat --paging=always -l txt /tmp/cursor-help.txt') ;;
    *) args+=("$1") ;;
  esac
  shift
done

[[ -f "$COMPOSE_DIR/docker-compose.yaml" ]] || die "no docker-compose.yaml in $COMPOSE_DIR"
compose=(docker compose -p $COMPOSE_PROJECT_NAME -f "$COMPOSE_DIR/docker-compose.yaml")

# Mount the host's Neovim config (settings/keymaps) read-only into the container
# when it exists; plugin data/state/cache stay container-local. Override the
# source with CLAUDE_NVIM_CONFIG, or set it empty to disable.
nvim_config="${CLAUDE_NVIM_CONFIG-$HOME/.config/nvim}"
if [[ -n "$nvim_config" && -d "$nvim_config" ]]; then
  export CLAUDE_NVIM_CONFIG="$nvim_config"
  compose+=(-f "$COMPOSE_DIR/nvim/docker-compose.nvim.yaml")
fi

# Mount the user's ~/.demos directory at /DEMOS when it exists, so demo material
# is shared in and out of the container. Override the source with CLAUDE_DEMOS,
# or set it empty to disable.
demos="${CLAUDE_DEMOS-$HOME/.demos}"
if [[ -n "$demos" && -d "$demos" ]]; then
  export CLAUDE_DEMOS="$demos"
  compose+=(-f "$COMPOSE_DIR/docker-compose.demos.yaml")
fi

# Optionally bind-mount a host directory at /SCREENSHOTS so screenshots can be
# shared in and out of the container. Resolve to an absolute path (compose reads
# relative bind sources from the compose-file dir) and create it on the host so
# it's owned by the user rather than root.
if [[ -n "$screenshots" ]]; then
  case "$screenshots" in /*) ;; *) screenshots="$PWD/$screenshots" ;; esac
  mkdir -p "$screenshots"
  export CLAUDE_SCREENSHOTS="$screenshots"
  compose+=(-f "$COMPOSE_DIR/docker-compose.screenshots.yaml")
fi

# Optionally bind-mount extra host directories alongside the project, each at
# /WORKSPACE/<basename> (matching how the project itself is mounted). Passed as
# `run -v` flags rather than a compose file so the count is unbounded. Resolve to
# absolute paths so the basename and the bind source are unambiguous.
run_mounts=()
mount_dsts=("$CLAUDE_MOUNT")
for src in ${also_mounts[@]+"${also_mounts[@]}"}; do
  case "$src" in /*) ;; *) src="$PWD/$src" ;; esac
  [[ -d "$src" ]] || die "--also-mount: no such directory '$src'"
  dst="/WORKSPACE/$(basename "$src")"
  for d in "${mount_dsts[@]}"; do
    [[ "$d" != "$dst" ]] || die "--also-mount: '$src' would collide at $dst"
  done
  mount_dsts+=("$dst")
  run_mounts+=(-v "$src:$dst")
done

if [[ $update -eq 1 ]]; then
  "${compose[@]}" build --pull --no-cache claude
fi

# Store a GitHub token in the persistent claude-data volume (one file per slot,
# written by entrypoint.sh). The value travels on stdin only — never in argv/env,
# never to the host disk or settings.json.
register_slot() {
  printf '%s' "$2" | "${compose[@]}" run --rm -T -e CLAUDE_GH_REGISTER="$1" claude true
}

# claude --gh-token SLOT[:TOKEN] — register a single slot. Omit TOKEN (or use
# "-") to enter it hidden / read it from a pipe.
if [[ -n "$register_spec" ]]; then
  rslot=${register_spec%%:*}
  case "$rslot" in
    pr|issue|deploy|ro) ;;
    *) die "unknown token slot '$rslot' (use pr, issue, deploy, or ro)" ;;
  esac
  if [[ "$register_spec" == *:* ]]; then token=${register_spec#*:}; else token="-"; fi
  if [[ -z "$token" || "$token" == "-" ]]; then
    if [[ -t 0 ]]; then
      printf 'Paste %s token (input hidden): ' "$rslot" >&2
      read -rs token; echo >&2
    else
      read -r token || true    # piped; capture partial input even without trailing newline
    fi
  fi
  [[ -n "$token" ]] || die "empty token for slot '$rslot'"
  register_slot "$rslot" "$token"
  exit $?
fi

# claude --gh-token-rotate — walk every slot in sequence, prompting for a freshly
# regenerated token. Blank input skips that slot, leaving its current token in place.
if [[ $rotate -eq 1 ]]; then
  [[ -t 0 ]] || die "--gh-token-rotate needs an interactive terminal"
  echo "Rotating GitHub tokens. Regenerate each at" >&2
  echo "  https://github.com/settings/personal-access-tokens" >&2
  echo "then paste below. Leave blank to skip a slot." >&2
  echo >&2
  for rslot in ro deploy issue pr; do
    printf 'Paste %s token (blank to skip, input hidden): ' "$rslot" >&2
    read -rs token; echo >&2
    if [[ -z "$token" ]]; then
      echo "claude: skipped '$rslot'" >&2
      continue
    fi
    register_slot "$rslot" "$token"
  done
  exit 0
fi

# Hand the chosen slot to entrypoint.sh, which resolves it to $GH_TOKEN inside
# the container. 'ro' is the default; missing 'pr'/'issue' tokens warn there.

# Same service, same entrypoint (it just execs its args) — only the command
# differs. compose's default command is already `claude`, so name the CLI
# explicitly only for cursor.
if [[ ${#cmd[@]} -eq 0 ]]; then
  case "$agent" in
    cursor) cmd=(claude cursor-agent) ;;
    *)      cmd=(claude) ;;
  esac
fi

exec "${compose[@]}" run --build --rm -e CLAUDE_GH_SLOT="$slot" ${run_mounts[@]+"${run_mounts[@]}"} "${cmd[@]}" ${args[@]:-}
