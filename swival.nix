{
  lib,
  python3Packages,
  fetchFromGitHub,
  fetchurl,
  git,
  makeWrapper,
  versionCheckHook,
  nix-update-script,
  # The `metaskills` extra runs Starlark workflow programs. It drags in a Go
  # toolchain at build time, so it is opt-in.
  withMetaskills ? false,
  # The upstream test suite (pytest) only runs when this is true, e.g. via
  # `pkgs.swival.override { doCheck = true; }`. buildPythonApplication ties
  # doInstallCheck to doCheck, so the flag is consumed here rather than
  # forwarded: the default build keeps versionCheckHook and the imports
  # check but skips pytest.
  doCheck ? false,
}:

python3Packages.buildPythonApplication rec {
  pname = "swival";
  version = "2.0.1";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "Swival";
    repo = "swival";
    tag = version;
    hash = "sha256-lxtvWnvAqqKnDGn2nJCecRd7hNMNrPnaxpJx+kAeYZU=";
  };

  patches = [
    # Test-only: tests/conftest.py::which_or_skip still realpaths the commands
    # it hands to swival, which runs the wrong applet for multi-call binaries
    # (Nix's coreutils, busybox). Upstream fixed the production code in 2.0.1
    # (commands now exec under their link's name, docs/upstream-issues.md §1),
    # but the helper still collapses the path before the tests see it (§2).
    # Without this patch 12 command-execution tests fail on Nix.
    ./nix/conftest-preserve-argv0.patch

    # Test-only: test_acp_client_connects_to_swival_acp_server locates the
    # swival binary as `Path(sys.executable).parent / "swival"`, which assumes
    # a venv layout. Under Nix the interpreter and the script live in
    # different store paths, so the patch lets the build point at the
    # installed binary via SWIVAL_TEST_BIN (set in preCheck). See
    # docs/upstream-issues.md §5.
    ./nix/acp-client-test-path.patch

    # Test-only: 2.0.1's test_homebrew_runtime_path.py assumes a distro
    # filesystem — its fake multicall binary calls `basename` (absent from the
    # sandbox's /usr/bin-less PATH) and its net_jail prefix is /bin/echo
    # (absent from the sandbox entirely). The patch swaps both for
    # sandbox-portable equivalents with identical semantics. See
    # docs/upstream-issues.md §6.
    ./nix/homebrew-test-sandbox-paths.patch
  ];

  build-system = [ python3Packages.hatchling ];

  # Upstream floors every dependency at whatever `uv lock` last resolved, and
  # nixpkgs carries slightly older point releases of the same majors. The test
  # suite runs green against them and gates every build, so the point skews
  # below are relaxed rather than packaged. `mcp` and
  # `google-cloud-aiplatform` used to be carried in this repo's overlay at the
  # exact upstream version; nixpkgs has since gained both (2.3.0 and 2.12.0,
  # one point release under upstream's floors), so they are relaxed here like
  # the rest.
  pythonRelaxDeps = [
    "boto3"
    "google-cloud-aiplatform"
    "httpx2"
    "litellm"
    "mcp"
    "starlette"
    "tiktoken"
    "uvicorn"
  ];

  dependencies =
    with python3Packages;
    [
      boto3
      fast-cipher
      google-cloud-aiplatform
      html-to-markdown
      httpx2
      litellm
      mcp
      prompt-toolkit
      rank-bm25
      rich
      starlette
      tiktoken
      uvicorn
    ]
    ++ lib.optionals withMetaskills optional-dependencies.metaskills;

  optional-dependencies = {
    metaskills = [ python3Packages.starlark-go ];
  };

  nativeBuildInputs = [ makeWrapper ];

  # swival shells out to git for its worktree, snapshot and skill commands.
  postInstall = ''
    wrapProgram $out/bin/swival \
      --prefix PATH : ${lib.makeBinPath [ git ]}
  '';

  nativeCheckInputs = [
    versionCheckHook
  ]
  ++ lib.optionals doCheck [
    git
    python3Packages.pytestCheckHook
  ];

  versionCheckProgramArg = "--version";

  # tiktoken downloads its BPE ranks on first use; without them swival silently
  # falls back to counting bytes and the token-budget tests do not hold.
  tiktokenCl100kBase = fetchurl {
    url = "https://openaipublic.blob.core.windows.net/encodings/cl100k_base.tiktoken";
    hash = "sha256-Ijkht27pm96ZW3/3OFE+7xAPtR0YyTWXoRO8/+hlsqc=";
  };

  preCheck = lib.optionalString doCheck ''
    export HOME=$(mktemp -d)

    # For the patched test_acp_client.py: the just-installed binary.
    # installCheckPhase runs after installPhase, so $out/bin/swival exists.
    export SWIVAL_TEST_BIN="$out/bin/swival"

    export TIKTOKEN_CACHE_DIR=$(mktemp -d)
    # tiktoken keys its cache by sha1 of the download URL.
    cp "$tiktokenCl100kBase" \
      "$TIKTOKEN_CACHE_DIR/9b5ad71b2ce5302211f9c61530b329a4922fc6a4"

    git config --global user.email nixbld@localhost
    git config --global user.name nixbld
    git config --global init.defaultBranch main
  '';

  # Wall-clock sensitive; upstream excludes these from `make test` too.
  disabledTestMarks = [ "stress" ];

  pythonImportsCheck = [ "swival" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Small, powerful CLI coding agent for open AI models";
    longDescription = ''
      swival is a terminal coding agent that drives open-weight and hosted
      LLMs through tool calls: reading and editing files, running commands,
      searching the web, and talking to MCP servers.
    '';
    homepage = "https://swival.dev/";
    changelog = "https://github.com/Swival/swival/blob/${version}/ChangeLog.md";
    license = lib.licenses.mit;
    mainProgram = "swival";
    maintainers = [ ];
    platforms = lib.platforms.unix;
  };
}
