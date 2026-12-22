build:
    nix build '.#swival'

run:
    nix run '.#swival'

develop:
    nix develop

test: check
    nix build '.#swival-with-tests'

test-mistral: check
    nix build '.#swival-mistral-with-tests'

check:
    nix flake check

flake-update: check
    nix flake update
    just -f{{justfile()}} test

alias d := develop
alias dev := develop
alias b := build
alias r := run
