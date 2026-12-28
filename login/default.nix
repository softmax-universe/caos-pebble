# The root flake's `login` package: caos-pebble-login (login.sh says what it
# does). pebble-tool is not packaged in nixpkgs, so the script runs it with
# uv, as rules/sdk installs it, against nixpkgs' Python 3.13 (pebble-tool
# does not support 3.14 yet). Keep the version with rules/app's.
{ pkgs, pebbleToolVersion ? "5.5.1" }:
pkgs.writeShellApplication {
  name = "caos-pebble-login";
  runtimeInputs = [ pkgs.uv pkgs.python313 pkgs.coreutils pkgs.findutils ];
  runtimeEnv = {
    PEBBLE_TOOL_VERSION = pebbleToolVersion;
    UV_PYTHON = "${pkgs.python313}/bin/python3.13";
    UV_PYTHON_DOWNLOADS = "never";
  };
  text = builtins.readFile ./login.sh;
}
