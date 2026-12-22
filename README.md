# swival.nix

Nix packaging for [swival](https://swival.dev/), a small CLI coding agent for
open AI models.

The package builds from upstream's tagged source. The upstream test suite
(pytest) is *not* run by default — it is the slow part of a from-source build.
Build with tests via `nix build .#swival-with-tests` (or
`pkgs.swival.override { doCheck = true; }`); the version check and import check
still run in every build. A dependency skew that would break swival at
runtime shows up as a failed `nix build .#swival-with-tests` instead.

## Usage

```console
$ nix run github:f0rki/swival.nix -- --help
$ nix profile install github:f0rki/swival.nix
```

```nix
{
  inputs.swival.url = "github:f0rki/swival.nix";

  outputs = { nixpkgs, swival, ... }: {
    # …either the package
    environment.systemPackages = [ swival.packages.x86_64-linux.default ];

    # …or the overlay, which also exposes the new Python packages under
    # `python3Packages`
    nixpkgs.overlays = [ swival.overlays.default ];
  };
}
```

## Layout

| Path | Purpose |
| --- | --- |
| `flake.nix` | Flake wiring: packages, overlay, dev shells, checks, formatter |
| `flake.lock` | Pins nixpkgs-unstable (`1e69be9`, 2026-12-17) |
| `swival.nix` | The package, written as a plain nixpkgs expression |
| `nix/python-overlay.nix` | Python deps nixpkgs does not carry at usable versions |
| `nix/python-modules/<name>/` | One nixpkgs-style expression per such dep |
| `nix/conftest-preserve-argv0.patch` | Test-only patch (see `docs/upstream-issues.md` §2) |
| `nix/acp-client-test-path.patch` | Test-only patch (see `docs/upstream-issues.md` §5) |
| `nix/homebrew-test-sandbox-paths.patch` | Test-only patch (see `docs/upstream-issues.md` §6) |
| `docs/upstream-issues.md` | Bugs found while packaging that belong upstream |
| `swival-src/` | Upstream checkout, reference only, gitignored |

`swival.nix` takes every dependency as a `callPackage` argument and reaches
for nothing outside nixpkgs — no flake inputs, no relative paths except the
one patch. It can be dropped into `pkgs/by-name/sw/swival/package.nix`
unchanged once its dependencies land in nixpkgs. Everything specific to *this*
repo lives under `nix/`.

## Flake outputs

| Output | What it is |
| --- | --- |
| `packages.<system>.swival`, `.default` | The CLI (tests skipped; version + import checks still run) |
| `packages.<system>.swival-with-tests` | Same build with the full pytest suite enabled |
| `packages.<system>.swival-mistral` | The f0rki fork (`mistral-support` branch), same expression — see below |
| `packages.<system>.swival-mistral-with-tests` | The fork with its test suite enabled |
| `overlays.default` | Adds `swival` and extends `pythonPackagesExtensions` |
| `devShells.<system>.default` | Upstream's own workflow: `uv`, `python3`, `ruff`, `git` |
| `devShells.<system>.nix` | swival's build closure, for hacking on the derivation |
| `checks.<system>.swival-with-tests`, `.swival-mistral-with-tests` | The test-enabled builds (so `nix flake check` runs both test suites) |
| `formatter.<system>` | `nixfmt-tree`; run `nix fmt` before committing |

Systems: `x86_64-linux`, `aarch64-linux`, `x86_64-darwin`, `aarch64-darwin`.
Only `x86_64-linux` has actually been built and tested.

The default dev shell sets `UV_PYTHON` to the nixpkgs interpreter and
`UV_PYTHON_DOWNLOADS=never`, so `uv sync` does not fetch a prebuilt CPython
that would not run on NixOS.

### The `metaskills` extra

Off by default, because it drags a Go toolchain into the build:

```nix
pkgs.swival.override { withMetaskills = true; }
```

It enables Starlark workflow programs (`(metaskill: starlark)` skills) via
`starlark-go`, and turns 21 otherwise-skipped tests into passing ones.

### The fork: `swival-mistral`

The flake also builds [f0rki's fork](https://github.com/f0rki/swival)
(`mistral-support` branch, Mistral provider support) with the *same*
`swival.nix` expression:

```console
$ nix build .#swival-mistral
$ nix profile install github:<you>/swival.nix#swival-mistral
```

- The branch is a plain source input pinned in `flake.lock`; re-pin it with
  `nix flake update swival-mistral`.
- The derivation reads the fork's version from its `pyproject.toml`, so
  `versionCheckHook` tracks the branch as it moves.
- Same dependency set and patches as upstream: the fork's
  `tests/conftest.py`, `tests/test_acp_client.py` and
  `tests/test_homebrew_runtime_path.py` are identical to upstream 2.0.1,
   so all three test patches apply unchanged. Its full suite — 7686 tests
   pass — runs in `.#swival-mistral-with-tests` and in `nix flake check`.
- The binary is still named `swival`, so it conflicts with upstream swival in
  the same profile — install one or the other.
- It is deliberately *not* in `overlays.default` (an overlay cannot see
  flake inputs); it exists as a package and check output only.

## Dependencies added on top of nixpkgs

nixpkgs supplies all but four of swival's dependencies. These are defined in
`nix/python-modules/` and injected through `nix/python-overlay.nix`:

| Package | Version | Why it is here |
| --- | --- | --- |
| `fast-cipher` | 0.3.0 | Absent from nixpkgs. Pure Python, trivial |
| `html-to-markdown` | 4.1.0 | Absent. PyO3/maturin extension; see notes below |
| `setuptools-golang` | 2.9.0 | Build-only, for `starlark-go` |
| `starlark-go` | 1.1.0rc1 | Only for the `metaskills` extra |

### Version floors that *are* relaxed

Everything else comes from nixpkgs, and a handful of those sit a point release
or two below the floors in upstream's `pyproject.toml`. Those floors are
relaxed with `pythonRelaxDeps`:

| Dependency | Upstream floor | nixpkgs has |
| --- | --- | --- |
| `litellm` | `==1.114.2` | 1.113.0 |
| `tiktoken` | `>=0.14.0` | 0.12.0 |
| `boto3` | `>=1.45.5` | 1.43.79 |
| `starlette` | `>=1.11.2` | 1.7.0 |
| `uvicorn` | `>=0.58.0` | 0.51.0 |
| `httpx2` | `>=2.18.1` | 2.13.1 |
| `mcp` | `>=2.4.0,<3` | 2.3.0 |
| `google-cloud-aiplatform` | `>=2.13.0,<3` | 2.12.0 |

**`litellm` is the loosest of these and the one to watch.** Upstream pinned
it exactly (`==1.114.2`), which usually signals a dependency on internals;
`pythonRelaxDeps` drops the pin. nixpkgs is one point release below it. The
test suite still covers it, but this is the most likely thing to break on a
future bump of either side.

## Per-package notes

Each of the added packages needed something non-obvious.

**`html-to-markdown`** — a PyO3 extension built with maturin. Two problems: the
sdist ships its `Cargo.lock` next to the member crate rather than at the
workspace root maturin resolves from, and that lock is missing both the
`html-to-markdown-rs` crate the module wraps and the member crate itself (see
`docs/upstream-issues.md` §3). A fixed-output derivation runs `cargo vendor`
*without* `--locked` so cargo can add the missing entries while keeping every
other pin, and emits both the completed lock and the vendor tree; the real
build consumes both offline. 4.1.0 needs rustc ≥ 1.99 (edition 2024) and
compiles ~460 crates, so expect a few minutes on a cold cache.

**`starlark-go`** — a cgo extension built by `setuptools-golang`, which wants
to run `go get` (network) during the build. The Go module graph is fetched once
in a fixed-output derivation via `go mod vendor`, then vendored in. 1.1.0rc1
ships the same `go.mod`/`go.sum` as 1.0.1, so the vendor tree — and its FOD
hash — is unchanged; its build-system additionally requires `wheel`.

**`setuptools-golang`** — carries one patch
(`nix-offline-and-distutils.patch`) doing two things: importing
`setuptools._distutils` instead of the stdlib `distutils` removed in Python
3.12, and skipping the `go get` when `GOFLAGS` already says `-mod=vendor`.

**`fast-cipher`** — two quirks: `tests/test_cross_impl.py` cross-checks
against a Node reference implementation, so that file is disabled; and the
0.3.0 sdist drops `tests/__init__.py`, which `tests/test_scanner.py`'s
relative import needs (see `docs/upstream-issues.md` §4), so `postPatch`
restores it.

## Test-suite handling

The default packages skip the test suite — pytest is the slow part of a
from-source build. `swival.nix` takes `doCheck ? false` (consumed locally, not
forwarded to `buildPythonApplication`, which would also disable the version
check) and the flake exposes the test-enabled builds as
`packages.<system>.swival-with-tests` / `.swival-mistral-with-tests` (and as the
flake's checks, so `nix flake check` runs both suites). When `doCheck` is true
the build runs upstream's full suite via `pytestCheckHook`. Adjustments:

- `disabledTestMarks = [ "stress" ]` — wall-clock-sensitive tests that
  upstream's own `make test` excludes too.
- `nix/conftest-preserve-argv0.patch` — `tests/conftest.py::which_or_skip`
  still realpaths the commands it hands to swival, which runs the wrong
  applet for multi-call binaries; without it 12 command-execution tests fail
  on Nix. Upstream fixed the production side in 2.0.1
  (`docs/upstream-issues.md` §1); the helper is §2.
- `nix/acp-client-test-path.patch` — one test located the swival binary as
  `Path(sys.executable).parent / "swival"` (a venv layout); the patch lets
  `preCheck` point it at the installed binary via `SWIVAL_TEST_BIN`. See
  `docs/upstream-issues.md` §5.
- `nix/homebrew-test-sandbox-paths.patch` — 2.0.1's new homebrew tests assume
  a distro filesystem (`basename` on PATH, `/bin/echo`); the patch swaps in
  sandbox-portable equivalents. See `docs/upstream-issues.md` §6.
- `preCheck` seeds **tiktoken's BPE ranks**. tiktoken downloads
  `cl100k_base.tiktoken` on first use; without it, swival's
  `_FallbackEncoder` counts raw bytes instead of tokens (600 bytes of
  `"hello "` measured as 604 "tokens" rather than 100). The file is fetched
  with `fetchurl` and placed under `TIKTOKEN_CACHE_DIR` at the sha1-of-URL name
  tiktoken expects.

  This is no longer required to keep the suite green. Up to 1.0.43 the missing
  ranks made the token-budget tests in `test_compact.py` fail with a
  `ContextOverflowError`; 1.0.44 changed swival to treat context sizes as
  estimates when tokenizer data is absent — warning once instead of compacting
  or clamping on a guess — and every release since passes with the seeding
  removed. It is kept so those tests measure real token counts
  rather than exercising the byte-count fallback.

`preCheck` also sets a writable `HOME` and a git identity, since a good number
of tests create real repositories.

## Runtime behaviour

- swival is wrapped so **`git`** is always on its `PATH` — it shells out to git
  for worktrees, snapshots and skills.
- Everything else it can drive (`node`, `npm`, `docker`, `delta`, `nono`, …)
  is discovered from the user's own `PATH` at runtime. That is
  upstream's design, and wrapping them in would be wrong.
- **tiktoken still fetches its ranks at runtime** on first use, caching under
  `~/.cache`. The seeding described above applies to the build only. With no
  network, swival falls back to byte counting, which makes its token budgeting
  pessimistic but not incorrect. Set `TIKTOKEN_CACHE_DIR` to pre-seed it.

## Updating

1. Bump `version` and `hash` in `swival.nix` — `nix-update swival` does both,
   and `passthru.updateScript` is wired up for it.
2. Diff upstream's `uv.lock` against what nixpkgs now ships. If a dependency
   has moved to a new major, or one of the packages in
   `nix/python-modules/` has landed in nixpkgs, adjust
   `nix/python-overlay.nix`. Dropping an entry there is the goal.
3. Re-check the relaxed floors in the table above; if nixpkgs has caught up,
   remove the name from `pythonRelaxDeps`.
4. `nix build .#swival-with-tests` (and `.#swival-mistral-with-tests` if the
   fork moved — re-pin it first with `nix flake update swival-mistral`; the
   fork package reads its version from the branch's `pyproject.toml`). The
   test suite gates the result — that is the point of running it there.
   `nix build .#swival` stays fast for iteration: it skips pytest but still
   runs the version and import checks.
5. `nix fmt` before committing.

To refresh a fixed-output hash, set it to
`sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=`, build, and copy the
`got:` value from the mismatch error.

## Known gaps

- Only `x86_64-linux` has been built and tested. The other three systems are
  declared but unverified; darwin in particular is untried.
- `meta.maintainers` is empty — fill it in before proposing any of this to
  nixpkgs.
- See `docs/upstream-issues.md` for bugs that should be filed rather than
  carried here.
