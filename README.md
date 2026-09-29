# swival.nix

Nix packaging for [swival](https://swival.dev/), a small CLI coding agent for
open AI models.

The package builds from upstream's tagged source and **runs the complete
upstream test suite as part of the build** — 6306 tests pass, 19 skip, 8 are
deselected (6314 pass with the optional `metaskills` extra enabled). A
dependency skew that would break swival at runtime shows up as a failed
`nix build` instead.

```console
$ nix run github:<you>/swival.nix -- --help
$ nix profile install github:<you>/swival.nix
```

> Replace `<you>` with wherever this repo ends up; there is no remote
> configured yet.

## Layout

| Path | Purpose |
| --- | --- |
| `flake.nix` | Flake wiring: packages, overlay, dev shells, checks, formatter |
| `flake.lock` | Pins nixpkgs-unstable (`aff8a0b`, 2026-09-10) |
| `swival.nix` | The package, written as a plain nixpkgs expression |
| `nix/python-overlay.nix` | Python deps nixpkgs does not carry at usable versions |
| `nix/python-modules/<name>/` | One nixpkgs-style expression per such dep |
| `nix/preserve-multicall-argv0.patch` | Patch applied to swival itself |
| `docs/upstream-issues.md` | Bugs found while packaging that belong upstream |
| `swival-src/` | Upstream checkout, reference only, gitignored |

`swival.nix` takes every dependency as a `callPackage` argument and reaches
for nothing outside nixpkgs — no flake inputs, no relative paths except the
one patch. It can be dropped into `pkgs/by-name/sw/swival/package.nix`
unchanged once its dependencies land in nixpkgs. Everything specific to *this*
repo lives under `nix/`.

## Usage

```nix
{
  inputs.swival.url = "github:<you>/swival.nix";

  outputs = { nixpkgs, swival, ... }: {
    # …either the package
    environment.systemPackages = [ swival.packages.x86_64-linux.default ];

    # …or the overlay, which also exposes the new Python packages under
    # `python3Packages`
    nixpkgs.overlays = [ swival.overlays.default ];
  };
}
```

### Flake outputs

| Output | What it is |
| --- | --- |
| `packages.<system>.swival`, `.default` | The CLI |
| `overlays.default` | Adds `swival` and extends `pythonPackagesExtensions` |
| `devShells.<system>.default` | Upstream's own workflow: `uv`, `python3`, `ruff`, `git` |
| `devShells.<system>.nix` | swival's build closure, for hacking on the derivation |
| `checks.<system>.swival` | The package (so `nix flake check` runs the test suite) |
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
`starlark-go`, and turns 8 otherwise-skipped tests into passing ones.

## Dependencies added on top of nixpkgs

nixpkgs supplies all but seven of swival's dependencies. These are defined in
`nix/python-modules/` and injected through `nix/python-overlay.nix`:

| Package | Version | Why it is here |
| --- | --- | --- |
| `fast-cipher` | 0.2.2 | Absent from nixpkgs. Pure Python, trivial |
| `html-to-markdown` | 3.14.3 | Absent. PyO3/maturin extension; see notes below |
| `google-cloud-aiplatform` | 2.1.3 | Absent. Needed by the `geap`/`vertexai` provider |
| `mcp` | 2.2.0 | **nixpkgs has 1.29.0, whose API swival cannot use** |
| `mcp-types` | 2.2.0 | Split out of `mcp` in 2.x |
| `setuptools-golang` | 2.9.0 | Build-only, for `starlark-go` |
| `starlark-go` | 1.0.1 | Only for the `metaskills` extra |

### Why `mcp` had to be bumped rather than relaxed

This was the one skew that could not be waved away. nixpkgs ships mcp 1.29.0;
swival is written against 2.x, and the two differ in ways that are not a
version-floor problem:

- `Tool.inputSchema` → `Tool.input_schema`
- `CallToolResult.isError` → `CallToolResult.is_error`
- `mcp.server.fastmcp.FastMCP` → `mcp.server.mcpserver.MCPServer`

Ten tests in `tests/test_mcp.py` fail against 1.29.0 with
`AttributeError: 'Tool' object has no attribute 'input_schema'`,
`'CallToolResult' object has no attribute 'is_error'` and
`unknown MCP tool: …`. mcp 2.2.0's own requirements are all satisfied by
nixpkgs (`httpx2>=2.5.0`, `starlette>=0.48.0`, `pydantic>=2.12`, …); the only
new thing it needs is `mcp-types`.

### Version floors that *are* relaxed

Everything else comes from nixpkgs, and a handful of those sit a point release
or two below the floors in upstream's `pyproject.toml`. Those floors are
relaxed with `pythonRelaxDeps`:

| Dependency | Upstream floor | nixpkgs has |
| --- | --- | --- |
| `litellm` | `>=1.102.0,<1.103` | 1.98.0 |
| `tiktoken` | `>=0.14.0` | 0.12.0 |
| `boto3` | `>=1.43.99` | 1.42.31 |
| `starlette` | `>=1.6.0` | 1.3.1 |
| `uvicorn` | `>=0.53.0` | 0.51.0 |
| `httpx2` | `>=2.13.0` | 2.9.1 |
| `prompt-toolkit` | `>=3.0.53` | 3.0.52 |

`hatchling` (`>=1.32.4` vs 1.31.0) is relaxed separately, by rewriting
`[build-system].requires` in `postPatch`, because build-backend requirements
are checked before `pythonRelaxDeps` gets a chance to act.

**`litellm` is the loosest of these and the one to watch.** Upstream pinned it
tightly (`>=1.102.0,<1.103`), which usually signals a dependency on internals;
`pythonRelaxDeps` drops both bounds. The gap widened at swival 1.0.45: the
floor moved from 1.98.0 — exactly what nixpkgs carries — to 1.102.0, so
nixpkgs is now four point releases below it rather than level with it. The test
suite still covers it, but this is the most likely thing to break on a future
bump of either side.

## Per-package notes

Each of the added packages needed something non-obvious.

**`html-to-markdown`** — a PyO3 extension built with maturin. Two problems: the
sdist ships its `Cargo.lock` next to the member crate rather than at the
workspace root maturin resolves from, and that lock is missing the
`html-to-markdown-rs` crate the module wraps (see
`docs/upstream-issues.md` §3). A fixed-output derivation runs `cargo vendor`
*without* `--locked` so cargo can add the one missing entry while keeping every
other pin, and emits both the completed lock and the vendor tree; the real
build consumes both offline. Compiles ~470 crates, so expect a few minutes on
a cold cache.

**`google-cloud-aiplatform`** — an 11 MB sdist whose whole dependency closure
already exists in nixpkgs. Caps `protobuf<7` while nixpkgs is on 7.35.1;
relaxed, since the generated bindings work against it. Its own tests talk to
the live Vertex AI API, so `doCheck = false`.

**`mcp` / `mcp-types`** — both use `uv-dynamic-versioning` with `vcs = "git"`,
which cannot derive a version from an sdist. `UV_DYNAMIC_VERSIONING_BYPASS`
supplies it. mcp's own suite needs dev-only plugins nixpkgs lacks
(`pytest-examples`, `inline-snapshot`, `dirty-equals`, `strict-no-cover`), so
it is skipped — the `test_mcp.py` tests in swival's own suite are the real
integration check, and they run in swival's build.

**`starlark-go`** — a cgo extension built by `setuptools-golang`, which wants
to run `go get` (network) during the build. The Go module graph is fetched once
in a fixed-output derivation via `go mod vendor`, then vendored in.

**`setuptools-golang`** — carries one patch
(`nix-offline-and-distutils.patch`) doing two things: importing
`setuptools._distutils` instead of the stdlib `distutils` removed in Python
3.12, and skipping the `go get` when `GOFLAGS` already says `-mod=vendor`.

**`fast-cipher`** — only quirk is that `tests/test_cross_impl.py` cross-checks
against a Node reference implementation; that file is disabled.

## Test-suite handling

The build runs upstream's full suite via `pytestCheckHook`. Three adjustments:

- `disabledTestMarks = [ "stress" ]` — wall-clock-sensitive tests that
  upstream's own `make test` excludes too.
- `disabledTests = [ "test_success_is_counted" ]` — resolves a hostname, which
  a Nix sandbox cannot do.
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
  or clamping on a guess — and 1.0.45 passes all 6306 tests with the seeding
  removed (verified). It is kept so those tests measure real token counts
  rather than exercising the byte-count fallback.

`preCheck` also sets a writable `HOME` and a git identity, since a good number
of tests create real repositories.

## Runtime behaviour

- swival is wrapped so **`git`** is always on its `PATH` — it shells out to git
  for worktrees, snapshots and skills.
- Everything else it can drive (`node`, `npm`, `docker`, `delta`, `nono`,
  `agentfs`, …) is discovered from the user's own `PATH` at runtime. That is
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
4. `nix build .#swival`. The test suite gates the result — that is the point of
   running it in the build.
5. `nix fmt` before committing.

To refresh a fixed-output hash, set it to
`sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=`, build, and copy the
`got:` value from the mismatch error.

## Known gaps

- Only `x86_64-linux` has been built and tested. The other three systems are
  declared but unverified; darwin in particular is untried.
- `meta.maintainers` is empty — fill it in before proposing any of this to
  nixpkgs.
- mcp's own test suite is not run (see above).
- See `docs/upstream-issues.md` for bugs that should be filed rather than
  carried here.
