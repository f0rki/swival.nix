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
}:

python3Packages.buildPythonApplication rec {
  pname = "swival";
  version = "1.0.43";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "Swival";
    repo = "swival";
    tag = version;
    hash = "sha256-l/ji/phgkHMPwq03U8t+OCIFRnWKjH/oPOafoXMiq3I=";
  };

  patches = [
    # swival execs the realpath of every command it resolves, which breaks
    # multi-call binaries: on Nix systems `which echo` points at
    # coreutils/bin/echo, a symlink to the single `coreutils` dispatcher that
    # picks its applet from argv[0]. Keep the looked-up path for exec, and
    # leave the realpath to the workspace-containment check that needs it.
    # Not a packaging workaround: it is an upstream bug that only shows up
    # on Nix-like systems. Write-up in docs/upstream-issues.md; drop this once
    # upstream carries the fix.
    ./nix/preserve-multicall-argv0.patch
  ];

  # nixpkgs is one point release behind the floor upstream's lockfile pinned;
  # nothing in the build config needs 1.32.
  postPatch = ''
    substituteInPlace pyproject.toml \
      --replace-fail 'requires = ["hatchling>=1.32.0"]' 'requires = ["hatchling"]'
  '';

  build-system = [ python3Packages.hatchling ];

  # Upstream floors every dependency at whatever `uv lock` last resolved, and
  # nixpkgs carries slightly older point releases of the same majors. The test
  # suite runs green against them; `mcp` was the one skew that mattered and is
  # packaged at the version upstream asks for instead of being relaxed.
  pythonRelaxDeps = [
    "boto3"
    "httpx2"
    "litellm"
    "prompt-toolkit"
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
    git
    python3Packages.pytestCheckHook
    versionCheckHook
  ];

  versionCheckProgramArg = "--version";

  # tiktoken downloads its BPE ranks on first use; without them swival silently
  # falls back to counting bytes and the token-budget tests do not hold.
  tiktokenCl100kBase = fetchurl {
    url = "https://openaipublic.blob.core.windows.net/encodings/cl100k_base.tiktoken";
    hash = "sha256-Ijkht27pm96ZW3/3OFE+7xAPtR0YyTWXoRO8/+hlsqc=";
  };

  preCheck = ''
    export HOME=$(mktemp -d)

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

  disabledTests = [
    # Resolves a hostname.
    "test_success_is_counted"
  ];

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
