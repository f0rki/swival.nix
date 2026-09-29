# Nix Flake Packaging 

This repository packages the swival LLM coding agent.

* `flake.nix`
* `swival.nix` - nix derivation suitable for upstream to main nixpkgs in the
  future.
* `./swival-src/` - a local clone of the swival repository, use as reference.
    * `./swival-src/homebrew-tap/Formula/swival.rb` - homebrew formula

## Git workflow

Commit directly to `main`. Do not create a feature branch for packaging work
such as version bumps — there is no review step to open one for.
