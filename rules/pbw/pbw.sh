# rules/pbw: build a Pebble app's .pbw with pebble build.
#
# Args:
#   project  the directory holding package.json and wscript, whole
#   sdk      rules/sdk's output
#
# Output: the .pbw, build.log, timings.txt (seconds per phase).
set -euo pipefail
fail() { echo "pbw: $*" >&2; exit 1; }
caos get /cas/args/pebble-lib
. /cas/args/pebble-lib

timings=/tmp/timings.txt
last=$SECONDS
mark() { printf '%-20s %4ds\n' "$1" $((SECONDS - last)) >> "$timings"; last=$SECONDS; }

[ -e /cas/args/sdk ] || fail "sdk is required: rules/sdk's output"
caos get -r /cas/args/sdk || fail "fetching sdk failed"
tar -xf /cas/args/sdk/pebble-sdk.tar -C /
mark 'unpack sdk'

[ -e /cas/args/project ] || fail "project is required: the directory holding package.json and wscript"
caos get -r /cas/args/project || fail "fetching project failed"
proj=/tmp/project
mkdir -p "$proj"
cp -rL /cas/args/project/. "$proj/"
chmod -R u+w "$proj"
cd "$proj"
[ -e package.json ] || fail "project holds no package.json"
[ -e wscript ] || fail "project holds no wscript"
rm -rf build
mark 'fetch+copy project'

log=/tmp/build.log
run_logged "$log" pebble build
mark 'pebble build'

# waf names the bundle after the directory it builds in, which here is
# always /tmp/project; name it after package.json's `name` instead.
name=$(python3 -c 'import json; print(json.load(open("package.json"))["name"])') || fail "package.json has no name"
[[ $name =~ ^[A-Za-z0-9._-]+$ ]] || name=app
out=/tmp/out
mkdir -p "$out"
[ -e build/project.pbw ] || { tail -n 50 "$log" >&2; fail "pebble build produced no build/project.pbw"; }
cp build/project.pbw "$out/$name.pbw"
cp "$log" "$out/build.log"
cp "$timings" "$out/timings.txt"
caos put "$out" /cas/out
