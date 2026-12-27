{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  outputs = { self, nixpkgs }:
    let
      pkgs = import nixpkgs { system = "x86_64-linux"; };
      login = import ./login { inherit pkgs; };
      workerRoot = pkgs.runCommand "login-test-worker" { } ''
        mkdir -p $out
        install -m 755 ${./worker} $out/worker
      '';
    in
    {
      packages.x86_64-linux.caosImage = pkgs.dockerTools.buildLayeredImage {
        name = "login-test";
        tag = "latest";
        contents = [ workerRoot login pkgs.bashInteractive pkgs.coreutils pkgs.gnugrep pkgs.findutils pkgs.cacert ];
        extraCommands = ''
          mkdir -p tmp var/tmp
          chmod 1777 tmp var/tmp
        '';
        config.Env = [
          "PATH=/bin"
          "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
        ];
      };
    };
}
