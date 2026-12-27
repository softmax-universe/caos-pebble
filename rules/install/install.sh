# rules/install: install a built .pbw on a watch, through the phone's
# CloudPebble developer connection.
#
# Args:
#   root        the .pbw, or a directory holding exactly one (what rules/app
#               and rules/pbw return)
#   timeout     optional, seconds before giving up (default 300)
#   request-id  makes each call its own run (an install is an effect)
#   sdk         bound by .caos-expr: rules/sdk's output, for pebble-tool
#
# Secret: /secret/pebble-login, the file `pebble login` writes
# (oauth_firebase/firebase_oauth_storage.json in pebble-tool's data
# directory). It holds a refresh token, so one copy keeps working.
#
# This job is the one that can read the login, so it runs nothing a caller
# wrote: no build (a project's wscript is code), only pebble-tool reading the
# .pbw. Build with rules/app first.
#
# Output (design/tool-contract.md): stdout, install.log, and `failed` when
# the install did not succeed.
set -euo pipefail
caos get /cas/args/pebble-lib
. /cas/args/pebble-lib

res=/tmp/out
mkdir -p "$res"
# answer [failed]: stdin becomes stdout; with an argument, the call failed.
answer() {
  cat > "$res/stdout"
  [ $# -eq 0 ] || printf '%s\n' "$1" > "$res/failed"
  caos put "$res" /cas/out
  exit 0
}

timeout=$(arg timeout 300)
[[ $timeout =~ ^[0-9]+$ ]] || echo "install: timeout must be a number of seconds, got '$timeout'" | answer 'bad timeout'

# The app.
if [ ! -e /cas/args/root ] && [ ! -L /cas/args/root ]; then
  echo "install: nothing is at root: root is the .pbw, or the tree rules/app returned (eval-path its directory and pass the hash)" | answer 'no root'
fi
caos get -r /cas/args/root
if [ -d /cas/args/root ]; then
  if [ -e /cas/args/root/package.json ] || [ -e /cas/args/root/wscript ]; then
    echo "install: root is a Pebble project, not a built app. Build it with rules/app and pass what that returns." | answer 'root is a project'
  fi
  mapfile -t pbws < <(find /cas/args/root/ -maxdepth 1 -name '*.pbw' | sort)
  [ ${#pbws[@]} -eq 1 ] || echo "install: root holds ${#pbws[@]} .pbw files at its top level; it must hold exactly one" | answer 'no single pbw'
  pbw=${pbws[0]}
else
  pbw=/cas/args/root
fi
name=$(basename "$pbw")
[ "$name" = root ] && name=app.pbw
cp -L "$pbw" "/tmp/$name"

# The login, where pebble-tool looks for it (util.get_persist_dir).
if [ ! -s /secret/pebble-login ]; then
  { echo "install: no pebble-login secret is granted to rules/install."
    echo "Run 'pebble login' on your own machine, then add its"
    echo "oauth_firebase/firebase_oauth_storage.json to your caos secret store as"
    echo "'pebble-login', with this rule as its reader (README.md, 'Installing on a watch')."
  } | answer 'no login'
fi
python3 - /secret/pebble-login <<'EOF' || echo "install: the pebble-login secret is not the JSON 'pebble login' writes, or it has no refresh_token" | answer 'bad login'
import json, sys
d = json.load(open(sys.argv[1]))
sys.exit(0 if d.get("refresh_token") else 1)
EOF

caos get -r /cas/args/sdk
tar -xf /cas/args/sdk/pebble-sdk.tar -C /
if [ -d "$HOME/.pebble-sdk" ]; then persist=$HOME/.pebble-sdk; else persist=$XDG_DATA_HOME/pebble-sdk; fi
mkdir -p "$persist/oauth_firebase"
(umask 077; cp /secret/pebble-login "$persist/oauth_firebase/firebase_oauth_storage.json")

# pebble-tool waits for the phone with no timeout of its own, and its exit
# status is not documented, so success is the line it prints.
log=$res/install.log
set +e
timeout "$timeout" pebble install --cloudpebble "/tmp/$name" </dev/null >"$log" 2>&1
status=$?
set -e
rm -f "$persist/oauth_firebase/firebase_oauth_storage.json"

if grep -q 'App install succeeded' "$log"; then
  { echo "Installed $name on the watch."; echo; cat "$log"; } | answer
fi
{
  if [ $status -eq 124 ]; then
    echo "install: gave up after ${timeout}s."
    if grep -q 'Waiting for phone' "$log"; then
      echo "The phone never connected: in the Pebble app, sign in to the same account and turn on Dev Connection for the watch (Devices tab, the watch's menu) while the watch is connected."
    fi
  else
    echo "install: pebble install did not report success (exit $status)."
  fi
  echo; tail -n 50 "$log"
} | answer 'install failed'
