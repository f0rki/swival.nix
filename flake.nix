{
  description = "swival - a small, powerful CLI coding agent for open AI models";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      forAllSystems = nixpkgs.lib.genAttrs systems;

      pkgsFor = forAllSystems (
        system:
        import nixpkgs {
          inherit system;
          overlays = [ self.overlays.default ];
        }
      );
    in
    {
      # Overlay adds `swival` plus the Python dependencies that are not (yet)
      # packaged in nixpkgs, so that `swival.nix` itself stays a plain
      # nixpkgs-style expression that could be upstreamed as-is.
      overlays.default = final: prev: {
        swival = final.callPackage ./swival.nix { };

        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (import ./nix/python-overlay.nix)
        ];
      };

      packages = forAllSystems (
        system:
        let
          pkgs = pkgsFor.${system};
        in
        {
          default = pkgs.swival;
          inherit (pkgs) swival;
        }
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = pkgsFor.${system};
        in
        {
          # Upstream's own workflow: `uv sync`, `make test`, `make lint`.
          default = pkgs.mkShell {
            packages = [
              pkgs.uv
              # Same interpreter the package is built against.
              pkgs.python3
              pkgs.ruff
              pkgs.git
            ];
            env.UV_PYTHON = pkgs.python3.interpreter;
            # Let uv build wheels against the nixpkgs interpreter instead of
            # downloading a prebuilt CPython that will not run on NixOS.
            env.UV_PYTHON_DOWNLOADS = "never";
          };

          # Shell with swival's runtime closure already present.
          nix = pkgs.mkShell {
            inputsFrom = [ pkgs.swival ];
            packages = [ pkgs.git ];
          };
        }
      );

      checks = forAllSystems (system: {
        inherit (self.packages.${system}) swival;
      });

      formatter = forAllSystems (system: pkgsFor.${system}.nixfmt-tree);
    };
}
