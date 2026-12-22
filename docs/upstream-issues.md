# Upstream issues found while packaging

Things that belong in swival itself rather than in this repo. Each one is
carried as a patch under `nix/` until upstream takes it.

Status key: **open** — found here, not yet filed upstream.

---

## 1. Resolved commands are exec'd by realpath, breaking multi-call binaries

- **Status:** open, not yet filed
- **Affects:** swival 1.0.45 through 2.0.0 (and every earlier version with
  this code; still present at `agent.py:9456` / `tools.py:3766` in 2.0.0)
- **Patch:** `nix/preserve-multicall-argv0.patch` (rebased per release)
- **Severity:** on NixOS, every allowlisted coreutils command fails. On a
  busybox-based system (Alpine, most containers) the same code runs the wrong
  applet.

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

- **Status:** open, folded into the same patch
- **Affects:** the test suite only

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
- **Affects:** swival 2.0.0 (test added with the ACP client mode in 1.9.x)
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
