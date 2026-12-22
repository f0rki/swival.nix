build:
    nix build '.#swival'

run:
    nix run '.#swival'

develop:
    nix develop

alias d := develop
alias dev := develop
alias b := build
alias r := run
