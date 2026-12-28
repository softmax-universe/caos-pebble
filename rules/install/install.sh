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
# finish [why]: answer with $res/stdout as written; with `why`, the call
# failed. fail_with WHY LINE...: answer with LINEs, failed.
finish() {
  [ $# -eq 0 ] || printf '%s\n' "$1" > "$res/failed"
  caos put "$res" /cas/out
  exit 0
}
fail_with() {
  local why=$1; shift
  printf '%s\n' "$@" > "$res/stdout"
  finish "$why"
}

timeout=$(arg timeout 300)
[[ $timeout =~ ^[1-9][0-9]*$ ]] || fail_with 'bad timeout' "install: timeout must be a number of seconds, got '$timeout'"

# The app.
if [ ! -e /cas/args/root ] && [ ! -L /cas/args/root ]; then
  fail_with 'no root' "install: nothing is at root: root is the .pbw, or the tree rules/app returned (eval-path its directory and pass the hash)"
fi
caos get -r /cas/args/root
if [ -d /cas/args/root ]; then
  if [ -e /cas/args/root/package.json ] || [ -e /cas/args/root/wscript ]; then
    fail_with 'root is a project' "install: root is a Pebble project, not a built app. Build it with rules/app and pass what that returns."
  fi
  mapfile -t pbws < <(find /cas/args/root/ -maxdepth 1 -name '*.pbw' | sort)
  [ ${#pbws[@]} -eq 1 ] || fail_with 'no single pbw' "install: root holds ${#pbws[@]} .pbw files at its top level; it must hold exactly one"
  pbw=${pbws[0]}
  name=$(basename "$pbw")
else
  pbw=/cas/args/root
  name=app.pbw
fi
cp -L "$pbw" "/tmp/$name"

# The login, where pebble-tool looks for it (util.get_persist_dir).
if [ ! -s /secret/pebble-login ]; then
  fail_with 'no login' \
    "install: no pebble-login secret is granted to rules/install." \
    "On your own machine, run" \
    "  nix run github:softmax-universe/caos-pebble#login -- --secrets-dir <your secrets directory>" \
    "then caos-cli secrets-push that directory (README.md, 'Installing on a watch')."
fi
if ! python3 -c 'import json, sys; sys.exit(0 if json.load(open(sys.argv[1])).get("refresh_token") else 1)' /secret/pebble-login 2>/dev/null; then
  fail_with 'bad login' "install: the pebble-login secret is not the JSON 'pebble login' writes, or it has no refresh_token"
fi

caos get -r /cas/args/sdk
tar -xf /cas/args/sdk/pebble-sdk.tar -C /
if [ -d "$HOME/.pebble-sdk" ]; then persist=$HOME/.pebble-sdk; else persist=$XDG_DATA_HOME/pebble-sdk; fi
mkdir -p "$persist/oauth_firebase"
# Written, not cp'd: cp keeps the secret's read-only mode, and pebble-tool
# writes the file back when it refreshes an expired ID token.
(umask 077; cat /secret/pebble-login > "$persist/oauth_firebase/firebase_oauth_storage.json")

# pebble-tool waits for the phone with no timeout of its own, and its exit
# status is not documented, so success is the line it prints. Unbuffered, so
# what it printed survives the timeout; stopped with SIGINT, so Python prints
# a traceback showing where it was waiting (SIGKILL 10 s later if it ignores
# that).
log=$res/install.log
# Which account the login is: the relay pairs tool and phone by user ID, and
# one email can be two accounts under different identity providers.
PYTHONUNBUFFERED=1 timeout 60 pebble login --status </dev/null 2>&1 \
  | grep -E '^(Firebase login status|Email|Identity provider|User ID):' >"$log" || true
set +e
PYTHONUNBUFFERED=1 timeout -s INT -k 10 "$timeout" pebble install --cloudpebble "/tmp/$name" </dev/null >>"$log" 2>&1
status=$?
set -e
rm -f "$persist/oauth_firebase/firebase_oauth_storage.json"

if grep -q 'App install succeeded' "$log"; then
  { echo "Installed $name on the watch."; echo; cat "$log"; } > "$res/stdout"
  finish
fi
{
  if [ $status -eq 124 ] || [ $status -eq 137 ]; then
    echo "install: gave up after ${timeout}s."
    if grep -q 'Waiting for phone' "$log"; then
      echo "The phone never connected. The phone app joins the relay when Dev Connection is turned on, not while it stays on: run this again and, once it is waiting, turn Dev Connection off and on (Pebble app, Devices tab, the watch's menu), signed in to the same account, with the watch connected."
    fi
  else
    echo "install: pebble install did not report success (exit $status)."
  fi
  echo; tail -n 80 "$log"
} > "$res/stdout"
finish 'install failed'
