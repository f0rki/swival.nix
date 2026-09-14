{
  lib,
  buildPythonPackage,
  fetchPypi,
  hatchling,
  uv-dynamic-versioning,
  anyio,
  httpx2,
  jsonschema,
  mcp-types,
  opentelemetry-api,
  pydantic,
  pyjwt,
  python-multipart,
  sse-starlette,
  starlette,
  typing-extensions,
  typing-inspection,
  uvicorn,
  python-dotenv,
  typer,
  rich,
  websockets,
}:

buildPythonPackage rec {
  pname = "mcp";
  version = "2.2.0";
  pyproject = true;

  src = fetchPypi {
    inherit pname version;
    hash = "sha256-LcN+yxl0vs3Ovb91YefBWgfbvyC6IboWw1k7MDizr70=";
  };

  build-system = [
    hatchling
    uv-dynamic-versioning
  ];

  # uv-dynamic-versioning derives the version from git, which an sdist has not
  # got.
  env.UV_DYNAMIC_VERSIONING_BYPASS = version;

  dependencies = [
    anyio
    httpx2
    jsonschema
    mcp-types
    opentelemetry-api
    pydantic
    python-multipart
    sse-starlette
    starlette
    typing-extensions
    typing-inspection
    uvicorn
  ]
  ++ [ pyjwt ]
  ++ pyjwt.optional-dependencies.crypto;

  optional-dependencies = {
    cli = [
      python-dotenv
      typer
    ];
    rich = [ rich ];
    ws = [ websockets ];
  };

  # The upstream suite needs a pile of dev-only plugins (pytest-examples,
  # inline-snapshot, dirty-equals, strict-no-cover) that nixpkgs does not
  # carry.
  doCheck = false;

  pythonImportsCheck = [
    "mcp"
    "mcp.client.sse"
    "mcp.client.streamable_http"
    "mcp.server.mcpserver"
  ];

  meta = {
    description = "Official Python SDK for the Model Context Protocol";
    homepage = "https://github.com/modelcontextprotocol/python-sdk";
    changelog = "https://github.com/modelcontextprotocol/python-sdk/releases/tag/v${version}";
    license = lib.licenses.mit;
    maintainers = [ ];
  };
}
