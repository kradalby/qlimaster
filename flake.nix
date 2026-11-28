{
  description = "qlimaster - keyboard-driven pub-quiz score manager";

  # Inputs are tack pins (.tack/pins.toml); `tack update` moves them. These
  # placeholders let a plain flake `follows` them (manic-systems/tack#260).
  inputs = {
    empty = {
      url = "file+https://raw.githubusercontent.com/NixOS/nixpkgs/619c39f6eac5d1ed6b8f073a9414baf7034b2356/nixos/tests/empty-file";
      flake = false;
    };
    nixpkgs.follows = "empty";
    go.follows = "empty";
    flake-utils.follows = "empty";
  };

  outputs =
    { ... }@args:
    let
      inputs = (import ./.tack) {
        overrides = args.tackOverrides or { };
        flakeInputs = args;
      };
      inherit (inputs) nixpkgs flake-utils kranix;
      kn = kranix.lib;

      callApp = pkgs: kn.callGoApp pkgs inputs.go ./package.nix { };

      common = pkgs: {
        inherit pkgs;
        root = ./.;
        pname = "qlimaster";
        inherit (callApp pkgs) vendorHash;
        # go.dev's newest Go; nixpkgs lags it.
        goSource = inputs.go;
        package = callApp pkgs;
      };
    in
    {
      overlays.default = final: _prev: {
        qlimaster = callApp final;
      };
    }
    # nixpkgs dropped x86_64-darwin.
    // flake-utils.lib.eachSystem [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        common' = common pkgs;
        tools = kn.goDevTools common';
        qlimaster = callApp pkgs;
      in
      {
        packages.default = qlimaster;

        apps =
          let
            # mkApp drops meta, and `nix flake check` warns on apps without it.
            mkApp =
              description: drv: flake-utils.lib.mkApp { inherit drv; } // { meta = { inherit description; }; };
          in
          {
            default = mkApp "Run the qlimaster TUI" qlimaster;
            test = mkApp "Run the Go tests with the race detector" (
              pkgs.writeShellApplication {
                name = "qlimaster-test";
                runtimeInputs = [
                  tools.go
                  pkgs.gcc
                ]; # -race needs cgo + a C compiler
                text = ''
                  export CGO_ENABLED=1
                  exec go test -race -cover ./...
                '';
              }
            );
            lint = mkApp "Run golangci-lint" (
              pkgs.writeShellApplication {
                name = "qlimaster-lint";
                runtimeInputs = [ tools.golangci-lint ];
                text = ''
                  export CGO_ENABLED=0
                  exec golangci-lint run --timeout=5m ./...
                '';
              }
            );
            fuzz = mkApp "Run a Go fuzz target in ./score" (
              pkgs.writeShellApplication {
                name = "qlimaster-fuzz";
                runtimeInputs = [ tools.go ];
                # -fuzz must match exactly one target; pass a name + duration:
                #   nix run .#fuzz -- FuzzParse 60s
                text = ''
                  export CGO_ENABLED=0
                  exec go test -fuzz="''${1:-FuzzParse}" -fuzztime="''${2:-30s}" ./score
                '';
              }
            );
          };

        formatter = kn.formatter common';

        checks = {
          # Runs the unit tests too; gotest-race adds -race.
          build = qlimaster;
          gotest-race = kn.goTest (common' // { goRace = true; });
          golangci-lint = kn.goLint common';
          formatting = kn.goFormat common';
        };

        devShells.default = pkgs.mkShell {
          packages = [
            tools.go
            tools.gopls
            tools.gotools
            tools.go-tools # staticcheck
            tools.golangci-lint
            tools.delve
            pkgs.gotestsum
            pkgs.git
            pkgs.gh
            pkgs.prek
            pkgs.goreleaser
          ];
          shellHook = ''
            # Never fetch a toolchain: a go.mod ahead of the pinned Go must be a
            # loud error, not a silent download from go.dev outside the store.
            export GOTOOLCHAIN=local
            echo "qlimaster dev shell"
            echo "  go:            $(go version | awk '{print $3}')"
            echo "  golangci-lint: $(golangci-lint --version 2>/dev/null | head -1)"
          '';
        };
      }
    );
}
