{
  lib,
  buildPythonPackage,
  fetchPypi,
  setuptools,
  go,
}:

buildPythonPackage rec {
  pname = "setuptools-golang";
  version = "2.9.0";
  pyproject = true;

  src = fetchPypi {
    pname = "setuptools_golang";
    inherit version;
    hash = "sha256-D2mWSI7SVLugHmeOrh/2j+IGiHhdikLw+q1DYcMWVSs=";
  };

  patches = [
    # distutils left the stdlib in Python 3.12; setuptools still vendors it.
    # The same patch also skips the `go get` that would otherwise need network
    # access when the module graph has already been vendored.
    ./nix-offline-and-distutils.patch
  ];

  build-system = [ setuptools ];

  dependencies = [ setuptools ];

  # Building the fixture extensions needs a writable module cache and network.
  doCheck = false;

  pythonImportsCheck = [ "setuptools_golang" ];

  passthru.go = go;

  meta = {
    description = "Setuptools plugin for building Go extension modules";
    homepage = "https://github.com/asottile/setuptools-golang";
    license = lib.licenses.mit;
    mainProgram = "setuptools-golang-build-manylinux-aarch64-wheels";
    maintainers = [ ];
  };
}
