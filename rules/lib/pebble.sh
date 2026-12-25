# rules/lib/pebble.sh: what rules/sdk and rules/pbw share, sourced by both.
# pebble-tool and the SDK install virtualenvs that name their own absolute
# paths, so the SDK that rules/sdk installs only runs at the SAME paths in
# rules/pbw; both take them from here.
#
# Bound into each rule as the `pebble-lib` arg (see each .caos-expr).

export HOME=/tmp/home
export XDG_DATA_HOME=$HOME/.local/share
export UV_TOOL_DIR=/tmp/pebble/tool
export UV_TOOL_BIN_DIR=/tmp/pebble/bin
export UV_CACHE_DIR=/tmp/uv-cache
export npm_config_cache=/tmp/npm-cache
export npm_config_update_notifier=false
export PATH=$UV_TOOL_BIN_DIR:$PATH
# Everything rules/sdk installs, and so everything its tar holds.
PEBBLE_PATHS=(/tmp/pebble "$XDG_DATA_HOME/pebble-sdk")
mkdir -p "$HOME"

# arg NAME DEFAULT: a string arg, or DEFAULT when it is not bound.
arg() {
  if [ -e "/cas/args/$1" ]; then caos get "/cas/args/$1"; tr -d '\n' < "/cas/args/$1"; else printf '%s' "$2"; fi
}

# run_logged LOG CMD...: run CMD with its output in LOG; on failure, the
# log's tail goes to stderr and the job fails.
run_logged() {
  local log=$1; shift
  if ! "$@" >>"$log" 2>&1; then
    echo "$*: failed; the last 200 lines of its log:" >&2
    tail -n 200 "$log" >&2
    exit 1
  fi
}
