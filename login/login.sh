# caos-pebble-login: sign in to a Pebble account with pebble-tool, on your
# own machine, and write the login into your caos secrets directory as the
# `pebble-login` secret that rules/install reads.
#
# Run through the root flake (README.md, "Installing on a watch"):
#   nix run github:softmax-universe/caos-pebble#login -- --secrets-dir DIR
#
# pebble-tool runs with uv against a HOME of its own, so the login never
# touches your own pebble-tool data and nothing is left behind but the files
# written to DIR. default.nix supplies uv, Python and the pebble-tool version.

usage() {
  cat <<EOF
Usage: caos-pebble-login --secrets-dir DIR [--reader LOCATOR] [PEBBLE_LOGIN_ARGS...]

Signs in with pebble-tool $PEBBLE_TOOL_VERSION ('pebble login', which opens a
browser), then writes the login as a caos secret:
  DIR/data/pebble-login.json  the file 'pebble login' writes (it holds a refresh token)
  DIR/pebble-login              its spec: name, value:@=, and the reader; written
                                only if absent, so its entropy and reader are kept
Then push DIR with caos-cli secrets-push.

  --secrets-dir DIR  your caos secrets directory (required)
  --reader LOCATOR   the tool granted the secret (default: rules/install on
                     caos-pebble's main branch)
Other arguments go to 'pebble login', e.g. --no-open-browser over SSH, where
the sign-in returns to localhost:60000: forward it (ssh -L 60000:localhost:60000).
EOF
}

secrets_dir=
reader='git+https://github.com/softmax-universe/caos-pebble?ref=refs/heads/main&dir=rules/install'
login_args=()
while [ $# -gt 0 ]; do
  case $1 in
    --secrets-dir=*) secrets_dir=${1#*=}; shift ;;
    --secrets-dir)
      [ $# -ge 2 ] || { usage >&2; exit 2; }
      secrets_dir=$2; shift 2 ;;
    --reader=*) reader=${1#*=}; shift ;;
    --reader)
      [ $# -ge 2 ] || { usage >&2; exit 2; }
      reader=$2; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) login_args+=("$1"); shift ;;
  esac
done
if [ -z "$secrets_dir" ]; then
  echo "caos-pebble-login: --secrets-dir is required: the directory of your caos secrets" >&2
  usage >&2
  exit 2
fi

# uv's cache stays where it is, so pebble-tool's wheels are fetched once.
UV_CACHE_DIR=${UV_CACHE_DIR:-$(uv cache dir)}
export UV_CACHE_DIR
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME=$work/home
export XDG_DATA_HOME=$HOME/.local/share XDG_CONFIG_HOME=$HOME/.config
export UV_TOOL_DIR=$work/uv-tools
mkdir -p "$HOME"

uv tool run --from "pebble-tool==$PEBBLE_TOOL_VERSION" pebble login "${login_args[@]}"

# pebble-tool's data directory differs by platform (util.get_persist_dir), so
# look for the file under the HOME it was given.
cred=$(find "$HOME" -type f -name firebase_oauth_storage.json | head -n 1)
if [ -z "$cred" ]; then
  echo "caos-pebble-login: pebble login wrote no firebase_oauth_storage.json; nothing was written" >&2
  exit 1
fi
if ! python3 -c 'import json, sys; sys.exit(0 if json.load(open(sys.argv[1])).get("refresh_token") else 1)' "$cred"; then
  echo "caos-pebble-login: the login has no refresh token, so it would stop working within the hour; nothing was written" >&2
  exit 1
fi

# data/: where value files sit, out of the top level, which secrets-push reads
# as specs. Made private only if this creates it.
if [ ! -d "$secrets_dir/data" ]; then
  mkdir -p "$secrets_dir/data"
  chmod 700 "$secrets_dir/data"
fi
value=$secrets_dir/data/pebble-login.json
(umask 077 && cp "$cred" "$value.tmp" && mv "$value.tmp" "$value")
echo "wrote $value"
spec=$secrets_dir/pebble-login
if [ -e "$spec" ]; then
  echo "kept $spec"
else
  (umask 077 && printf 'name=pebble-login\nvalue:@=data/pebble-login.json\nreader:@@=%s\n' "$reader" > "$spec")
  echo "wrote $spec"
fi
cat <<EOF

Now push the directory (secrets-init first if it has no keys yet):
  caos-cli secrets-push --dir=$secrets_dir --server=<your caos server>
EOF
