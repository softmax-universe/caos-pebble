{
  # images/pebble: the image every rule here runs on. Python and uv for
  # pebble-tool (which installs the Pebble SDK and runs its waf build), Node
  # for PebbleKit JS bundling, and the shell tools the rule scripts use. A
  # script worker: /worker runs the `worker1` script a rule curries on.
  #
  # The Pebble SDK and its ARM toolchain are prebuilt generic-Linux binaries
  # that pebble-tool downloads. They expect the usual /lib64 loader, so the
  # image provides one (glibc's) and LD_LIBRARY_PATH carries the libraries
  # they link against, as nix-ld would on NixOS.
  #
  # Built against the repository's root flake.lock, bound by .caos-expr.
  description = "caos-pebble: pebble-tool's runtime, for building Pebble apps";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };

      python = pkgs.python313;

      # What the prebuilt SDK binaries (arm-none-eabi toolchain, qemu) link.
      libs = pkgs.lib.makeLibraryPath (with pkgs; [
        stdenv.cc.cc.lib zlib ncurses libffi openssl expat xz bzip2
        pixman glib libpng libjpeg SDL2 libslirp freetype
      ]);

      # /lib64/ld-linux-x86-64.so.2, for binaries built for a generic Linux.
      loader = pkgs.runCommand "caos-pebble-loader" { } ''
        mkdir -p $out/lib64
        ln -s ${pkgs.glibc}/lib/ld-linux-x86-64.so.2 $out/lib64/ld-linux-x86-64.so.2
      '';

      workerRoot = pkgs.runCommand "caos-pebble-worker" { } ''
        mkdir -p $out
        install -m 755 ${./worker} $out/worker
      '';
    in
    {
      packages.${system}.caosImage = pkgs.dockerTools.buildLayeredImage {
        name = "caos-pebble";
        tag = "latest";
        contents = [
          workerRoot
          loader
          pkgs.bashInteractive
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          pkgs.gnused
          pkgs.gawk
          pkgs.gnutar
          pkgs.gzip
          pkgs.xz
          pkgs.bzip2
          pkgs.unzip
          pkgs.which
          pkgs.file
          pkgs.curl
          pkgs.cacert
          pkgs.git
          python
          pkgs.uv
          pkgs.nodejs
        ];
        # pebble-tool links its data directory at /var/tmp/pebble-sdk, a
        # fixed path, and the worker runs as an unprivileged user.
        extraCommands = ''
          mkdir -p var/tmp
          chmod 1777 var/tmp
        '';
        config.Env = [
          "PATH=/bin"
          "LD_LIBRARY_PATH=${libs}"
          "UV_PYTHON=${python}/bin/python3.13"
          "UV_PYTHON_DOWNLOADS=never"
          "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
          "NIX_SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
          "REQUESTS_CA_BUNDLE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
        ];
      };
    };
}
