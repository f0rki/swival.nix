{
  lib,
  stdenv,
  buildPythonPackage,
  fetchPypi,
  setuptools,
  setuptools-scm,
  setuptools-golang,
  wheel,
  go,
  cacert,
  pytestCheckHook,
}:

let
  pname = "starlark-go";
  version = "1.1.0rc1";

  src = fetchPypi {
    pname = "starlark_go";
    inherit version;
    hash = "sha256-3ybRYHquJ1OCSP+CUuabeIkjMMJEK2JqUlleyEvM7Vs=";
  };

  # setuptools-golang shells out to `go build`, which wants the module graph on
  # disk. Fetch it once as a fixed-output derivation and vendor it into the
  # build tree, so the actual build runs with the network switched off.
  goVendor = stdenv.mkDerivation {
    name = "${pname}-${version}-go-vendor";
    inherit src;

    nativeBuildInputs = [
      go
      cacert
    ];

    impureEnvVars = lib.fetchers.proxyImpureEnvVars;

    dontConfigure = true;

    buildPhase = ''
      runHook preBuild
      export HOME=$TMPDIR
      export GOPATH=$TMPDIR/go
      export GOFLAGS=-mod=mod
      go mod vendor
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      cp -r vendor $out
      runHook postInstall
    '';

    dontFixup = true;

    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    # Unchanged from 1.0.1: 1.1.0rc1 ships the same go.mod/go.sum, so
    # `go mod vendor` produces a byte-identical tree.
    outputHash = "sha256-pFX3bPGcQf4jkeBR3DOtkWHFEmjV4h8on+RNCPqrlvo=";
  };
in
buildPythonPackage {
  inherit pname version src;
  pyproject = true;

  build-system = [
    setuptools
    setuptools-scm
    setuptools-golang
    wheel
  ];

  nativeBuildInputs = [ go ];

  postPatch = ''
    cp -r ${goVendor} vendor
    chmod -R u+w vendor
  '';

  env = {
    SETUPTOOLS_SCM_PRETEND_VERSION = version;
    GOFLAGS = "-mod=vendor";
    GOTOOLCHAIN = "local";
    CGO_ENABLED = "1";
  };

  preBuild = ''
    export HOME=$TMPDIR
    export GOPATH=$TMPDIR/go
    export GOCACHE=$TMPDIR/go-cache
  '';

  nativeCheckInputs = [ pytestCheckHook ];

  pythonImportsCheck = [ "starlark_go" ];

  meta = {
    description = "Python bindings for the Go implementation of Starlark";
    homepage = "https://github.com/caketop/python-starlark-go";
    license = lib.licenses.asl20;
    maintainers = [ ];
  };
}
