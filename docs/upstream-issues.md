# Upstream issues found while packaging

Things that belong in swival itself rather than in this repo. Open ones are
carried as patches under `nix/` until upstream takes them.

Status key: **open** — found here, not yet filed upstream;
**fixed** — upstream has taken it, patch dropped.

---

## 1. Resolved commands are exec'd by realpath, breaking multi-call binaries

- **Status:** fixed upstream in 2.0.1
- **Affects:** swival 1.0.45 through 2.0.0 (and every earlier version with
  this code)
- **Patch:** was `nix/preserve-multicall-argv0.patch`; dropped in 2.0.1.
  Only the test-helper hunk survives, as `nix/conftest-preserve-argv0.patch`
  (see §2).
- **Severity:** on NixOS, every allowlisted coreutils command fails. On a
  busybox-based system (Alpine, most containers) the same code runs the wrong
  applet.

### The upstream fix (2.0.1)

`resolve_commands()` now keeps the realpath for the workspace-containment
check but execs the path the `PATH` lookup produced, *unless* that path (or
any link followed to reach it) traverses a directory the model can write —
then it keeps the realpath, since a model-writable symlink could point
anywhere:

```python
found = Path(cmd_path).absolute()
abs_path = found.resolve()
if abs_path.is_relative_to(base_resolved):
    raise ConfigError(...)
# Programs like cargo or a venv's python need to run under the name of their link.
# But we can't trust a link that the model could change.
if not _goes_through(found, [base_resolved, *writable_dirs]):
    abs_path = found
resolved_commands[name] = str(abs_path)
```

The `--yolo` path in `tools.py` likewise uses `Path(found).absolute()`.
This is a superset of what the carried patch did, plus the writable-dir
guard. Verified from Nix: with the production hunks dropped, the
command-execution tests that hand swival its *own* resolution now pass; the
ones that still fail do so only because the test helper pre-collapses paths
(§2).

### What happens

`swival --commands 'ls,cat,echo' …` resolves each name through `PATH` and then
stores its **realpath**:

```python
# swival/agent.py, _resolve_commands()
cmd_path = shutil.which(name, path=child_path)
...
abs_path = Path(cmd_path).resolve()
if abs_path.is_relative_to(base_resolved):
    raise ConfigError(...)           # workspace-containment check
resolved_commands[name] = str(abs_path)   # <-- realpath is what gets exec'd
```

`resolved_commands[name]` is later used directly as `argv[0]`:

```python
# swival/tools.py
proc = subprocess.Popen(_jail([resolved_path] + command[1:], net_jail), ...)
```

The `--yolo` path in `swival/tools.py` does the same thing with
`Path(found).resolve()`.

On Nix systems `/…/coreutils-9.11/bin/echo` is a **symlink to a single
multi-call binary** named `coreutils`, which selects its applet from
`argv[0]`. Collapsing the symlink hands it `argv[0] = ".../bin/coreutils"`, so
instead of echoing it prints usage and exits 1:

```
Exit code: 1
Try '/nix/store/…-coreutils-9.11/bin/coreutils --help' for more information.
```

busybox works the same way, so `ls`, `cat`, `echo`, `sed`, … all misbehave
there too.

### Reproducing without Nix

```console
$ busybox --install -s /tmp/bb
$ PATH=/tmp/bb:$PATH swival --commands echo 'run echo hello'
```

### Suggested fix

Keep the realpath for the security check — it is the right thing to inspect,
since the check is about where the executable *actually* lives — but exec the
path the `PATH` lookup produced:

```python
abs_path = Path(cmd_path).resolve()
if abs_path.is_relative_to(base_resolved):
    raise ConfigError(...)
resolved_commands[name] = str(Path(cmd_path).absolute())
```

This is what `nix/preserve-multicall-argv0.patch` does, at both call sites
plus the `which_or_skip` helper in `tests/conftest.py`, which resolves the
same way and so hides the bug from the test suite.

### Test evidence

With stock 1.0.45 on nixpkgs, 24 tests fail across `test_run_command.py`,
`test_yolo.py`, `test_command_middleware.py`, `test_files_option.py` and
`test_tools.py`, all with the `Try '…/coreutils --help'` message. With the
patch applied, all 24 pass.

---

## 2. `tests/conftest.py::which_or_skip` hides the above

- **Status:** open, not yet filed
- **Affects:** the test suite only; still present at `tests/conftest.py:212`
  in 2.0.1 (upstream fixed the production code in §1 but not the helper)
- **Patch:** `nix/conftest-preserve-argv0.patch` (test-only since 2.0.1)

```python
def which_or_skip(name: str) -> str:
    path = shutil.which(name)
    ...
    return str(Path(path).resolve())
```

Because the helper resolves symlinks itself, tests hand swival an
already-collapsed path and never exercise the symlink case. On a distro with
separate coreutils binaries this is invisible; on Nix or busybox it turns into
the failures above. Using `.absolute()` makes the helper pass through whatever
`PATH` lookup found, which is what production code sees.

### Test evidence on 2.0.1

With upstream's production fix in place but the helper unpatched, 12
command-execution tests in `test_run_command.py` / `test_yolo.py` /
`test_command_middleware.py` fail on Nix with the multicall usage error
(`Try '/nix/store/…-coreutils/bin/coreutils --help'`): the tests hand swival
the collapsed dispatcher path as `argv[0]`. With `nix/conftest-preserve-argv0.patch`
applied, the same subset passes 217/217.

---

## 3. `html-to-markdown` ships an incomplete `Cargo.lock` (third party)

- **Status:** open, not filed
- **Affects:** <https://github.com/xberg-io/html-to-markdown>, not swival;
  seen in 3.14.3 and again in 4.1.0
- **Worked around in:** `nix/python-modules/html-to-markdown/default.nix`

The sdist's `crates/html-to-markdown-py/Cargo.lock` cannot be resolved
offline. In 3.14.3 it had 469 entries but no entry for
`html-to-markdown-rs`, the crate the extension module is a thin wrapper
around, even though `crates/html-to-markdown-py/Cargo.toml` depends on it
from crates.io. In 4.1.0 it has 462 entries and is missing **both**
`html-to-markdown-rs` and the `html-to-markdown-py` member crate itself.
`cargo build --locked` from an unpacked sdist therefore cannot resolve:

```
error: no matching package named `html-to-markdown-rs` found
```

Any offline or hash-pinned build (Nix, Guix, Bazel, a vendored CI cache) hits
this. The lock appears to have been generated in a workspace where those
crates were path members and then stripped on publish.

The workaround here runs `cargo vendor` **without** `--locked` inside a
fixed-output derivation so cargo may add the missing entries, keeping every
other pin from the shipped lock; the FOD hash then covers the completed lock
and the vendor tree together.

---

## 4. `fast-cipher` 0.3.0's sdist drops `tests/__init__.py` (third party)

- **Status:** open, not filed
- **Affects:** <https://pypi.org/project/fast-cipher/> 0.3.0, not swival
- **Worked around in:** `nix/python-modules/fast-cipher/default.nix`
  (`postPatch` restores the file)

0.3.0 added `tests/test_scanner.py`, which imports
`from .test_tokens import KEY, SAMPLE_TOKENS`. The git repo has
`tests/__init__.py`; the sdist does not, so pytest imports `test_scanner`
as a top-level module and the relative import fails at collection:

```
E   ImportError: attempted relative import with no known parent package
```

Any sdist-based test run (not just Nix) hits this.

---

## 5. `test_acp_client_connects_to_swival_acp_server` assumes a venv layout

- **Status:** open, not yet filed
- **Affects:** swival 2.0.0 and 2.0.1 (still at `tests/test_acp_client.py:1031`
  in 2.0.1; test added with the ACP client mode in 1.9.x)
- **Patch:** `nix/acp-client-test-path.patch` (test-only)

```python
swival_bin = str(Path(sys.executable).parent / "swival")
```

The test derives the swival binary's path from the running interpreter,
which only works when the `swival` script is installed next to `python` —
true in upstream's uv-managed venv, false anywhere the two are installed
separately (Nix store paths, distro packages, `pip install --user`).

The patch lets the build override the path through a `SWIVAL_TEST_BIN`
environment variable, falling back to upstream's derivation when the
variable is unset, so the test still runs unchanged elsewhere.

---

## 6. 2.0.1's homebrew runtime-path tests assume a distro filesystem

- **Status:** open, not yet filed
- **Affects:** swival 2.0.1, `tests/test_homebrew_runtime_path.py`
  (new in 2.0.1)
- **Patch:** `nix/homebrew-test-sandbox-paths.patch` (test-only)

Two assumptions break in the Nix build sandbox, which has no `/usr/bin`
and only `/bin/sh` in `/bin`:

1. The `TestResolveCommandsSymlinks` fixture writes a fake multicall binary
   `#!/bin/sh\nbasename "$0"` and sets `PATH` to `user_bin:/usr/bin:/bin`.
   `basename` is not on that PATH in the sandbox, so the script exits 127
   (`basename: not found`) and `test_symlink_keeps_its_own_name` fails.
2. `test_network_jail_gets_the_real_program` uses `net_jail=["/bin/echo"]`
   as a stand-in jail prefix that echoes its argument; `/bin/echo` does not
   exist in the sandbox, so the spawn fails.

The patch replaces `basename "$0"` with the shell-builtin `echo "${0##*/}"`
and the `/bin/echo` prefix with
`[sys.executable, "-c", "import sys; print(sys.argv[1])"]` — identical
semantics, no distro filesystem assumptions. Note the tests still verify
the real behavior: the `resolve_commands` assert in
`test_symlink_keeps_its_own_name` passes unpatched on Nix, confirming
upstream's §1 fix preserves the link path.
