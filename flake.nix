{
  description = "swival - a small, powerful CLI coding agent for open AI models";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # f0rki's fork with Mistral provider support, tracked as a plain source
    # input pinned in flake.lock. Re-pin with `nix flake update swival-mistral`.
    swival-mistral = {
      url = "github:f0rki/swival/mistral-support";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      swival-mistral,
    }:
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

      # The fork's declared version, read from its pyproject so the
      # derivation (and versionCheckHook) always matches what the binary
      # reports, even as the branch moves.
      forkVersion =
        (builtins.fromTOML (builtins.readFile "${swival-mistral.outPath}/pyproject.toml")).project.version;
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

          # The fork, built by the same swival.nix expression: same
          # dependency set and patches (its tests/conftest.py,
          # tests/test_acp_client.py and tests/test_homebrew_runtime_path.py
          # are identical to upstream 2.0.1).
          swival-mistral = pkgs.swival.overrideAttrs (old: {
            src = swival-mistral.outPath;
            version = forkVersion;
            passthru = (old.passthru or { }) // {
              # The fork tracks a branch pin, not upstream tags; re-pin
              # with `nix flake update swival-mistral` instead.
              updateScript = null;
            };
            meta = old.meta // {
              description = "Small, powerful CLI coding agent (f0rki fork, mistral-support branch)";
              homepage = "https://github.com/f0rki/swival";
              changelog = "https://github.com/f0rki/swival/commits/mistral-support";
            };
          });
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
        inherit (self.packages.${system}) swival swival-mistral;
      });

      formatter = forAllSystems (system: pkgsFor.${system}.nixfmt-tree);
    };
}
