{
  lib,
  buildPythonPackage,
  fetchPypi,
  hatchling,
  uv-dynamic-versioning,
  pydantic,
  typing-extensions,
}:

buildPythonPackage rec {
  pname = "mcp-types";
  version = "2.2.0";
  pyproject = true;

  src = fetchPypi {
    pname = "mcp_types";
    inherit version;
    hash = "sha256-0+1TcD3dENnGOZ8p0yK7ZvP2erQTSKyFVroj4H/t760=";
  };

  build-system = [
    hatchling
    uv-dynamic-versioning
  ];

  # uv-dynamic-versioning derives the version from git, which an sdist has not
  # got.
  env.UV_DYNAMIC_VERSIONING_BYPASS = version;

  dependencies = [
    pydantic
    typing-extensions
  ];

  # The sdist carries the generated models only; tests live in the monorepo.
  doCheck = false;

  pythonImportsCheck = [ "mcp_types" ];

  meta = {
    description = "Generated Pydantic models for the Model Context Protocol schema";
    homepage = "https://github.com/modelcontextprotocol/python-sdk";
    license = lib.licenses.mit;
    maintainers = [ ];
  };
}
