# Python package-set overlay: everything swival depends on that nixpkgs does
# not (yet) ship. Each entry is a self-contained nixpkgs-style expression, so
# they can be moved to `pkgs/development/python-modules/` unchanged.
#
# `mcp`, `mcp-types` and `google-cloud-aiplatform` used to live here too;
# nixpkgs now carries all three at one point release under upstream's floors,
# which swival.nix relaxes like its other point skews.
final: prev: {
  fast-cipher = final.callPackage ./python-modules/fast-cipher { };
  html-to-markdown = final.callPackage ./python-modules/html-to-markdown { };

  # Only needed for swival's optional `metaskills` extra.
  setuptools-golang = final.callPackage ./python-modules/setuptools-golang { };
  starlark-go = final.callPackage ./python-modules/starlark-go { };
}
