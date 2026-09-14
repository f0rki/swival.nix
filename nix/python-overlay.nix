# Python package-set overlay: everything swival depends on that nixpkgs does
# not (yet) ship. Each entry is a self-contained nixpkgs-style expression, so
# they can be moved to `pkgs/development/python-modules/` unchanged.
final: prev: {
  fast-cipher = final.callPackage ./python-modules/fast-cipher { };
  html-to-markdown = final.callPackage ./python-modules/html-to-markdown { };
  google-cloud-aiplatform = final.callPackage ./python-modules/google-cloud-aiplatform { };

  # nixpkgs is still on mcp 1.x, whose Python API predates the
  # snake_case/`mcp-types` split that swival is written against.
  mcp = final.callPackage ./python-modules/mcp { };
  mcp-types = final.callPackage ./python-modules/mcp-types { };

  # Only needed for swival's optional `metaskills` extra.
  setuptools-golang = final.callPackage ./python-modules/setuptools-golang { };
  starlark-go = final.callPackage ./python-modules/starlark-go { };
}
