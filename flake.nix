{
  # The repository's ONE nixpkgs pin. Every image here (images/*) is a flake
  # that declares `inputs.nixpkgs`, and caos' flake-builder places this lock
  # beside it (`--lock:@=DEEP-DEPS/flake.lock`). Move the pin with caos'
  # flake-update tool on this directory, and every image follows. The images
  # read only the lock, so the outputs below re-key nothing.
  #
  # Its one output is for your own machine: `login` (login/), which signs in
  # to a Pebble account and writes the `pebble-login` secret rules/install
  # reads:
  #   nix run github:softmax-universe/caos-pebble#login -- --secrets-dir DIR
  description = "caos-pebble: the nixpkgs pin for every image here, and the Pebble login for rules/install";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAll (pkgs: rec {
        login = import ./login { inherit pkgs; };
        default = login;
      });
    };
}
