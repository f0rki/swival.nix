{
  lib,
  buildPythonPackage,
  fetchPypi,
  setuptools,
  pytestCheckHook,
}:

buildPythonPackage rec {
  pname = "fast-cipher";
  version = "0.2.2";
  pyproject = true;

  src = fetchPypi {
    pname = "fast_cipher";
    inherit version;
    hash = "sha256-Pw5Wv7UMYuWq/1tbls4KDrlujWn76cLaIwdtrWgs+Yw=";
  };

  build-system = [ setuptools ];

  nativeCheckInputs = [ pytestCheckHook ];

  # Cross-checks the Python cipher against a reference Node implementation.
  disabledTestPaths = [ "tests/test_cross_impl.py" ];

  pythonImportsCheck = [ "fast_cipher" ];

  meta = {
    description = "FAST format-preserving encryption cipher in pure Python";
    homepage = "https://pypi.org/project/fast-cipher/";
    license = lib.licenses.mit;
    maintainers = [ ];
  };
}
