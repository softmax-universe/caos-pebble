# rules/sdk: install pebble-tool and one Pebble SDK.
#
# Args:
#   version       optional, the SDK version (default 4.44)
#   tool-version  optional, the pebble-tool version (default 5.5.1)
#
# Output: pebble-sdk.tar (everything under PEBBLE_PATHS, which rules/pbw
# unpacks at /), sdk.log.
set -euo pipefail
fail() { echo "sdk: $*" >&2; exit 1; }
caos get /cas/args/pebble-lib
. /cas/args/pebble-lib

version=$(arg version 4.44)
[[ $version =~ ^[0-9]+(\.[0-9]+)*$ ]] || fail "version must be an SDK version such as 4.44, got '$version'"
tool=$(arg tool-version 5.5.1)
[[ $tool =~ ^[0-9]+(\.[0-9]+)*$ ]] || fail "tool-version must be a pebble-tool version such as 5.5.1, got '$tool'"

log=/tmp/sdk.log
run_logged "$log" uv tool install "pebble-tool==$tool"
run_logged "$log" pebble sdk install "$version" </dev/null
run_logged "$log" pebble sdk activate "$version"
run_logged "$log" pebble sdk list

out=/tmp/out
mkdir -p "$out"
tar -cf "$out/pebble-sdk.tar" -C / "${PEBBLE_PATHS[@]#/}"
cp "$log" "$out/sdk.log"
caos put "$out" /cas/out
