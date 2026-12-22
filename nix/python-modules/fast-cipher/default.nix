{
  lib,
  buildPythonPackage,
  fetchPypi,
  setuptools,
  pytestCheckHook,
}:

buildPythonPackage rec {
  pname = "fast-cipher";
  version = "0.3.0";
  pyproject = true;

  src = fetchPypi {
    pname = "fast_cipher";
    inherit version;
    hash = "sha256-0VU23u7UtAAW+5UFBtUMP3zNQr/seNdSyAIiNDUzRfs=";
  };

  build-system = [ setuptools ];

  # 0.3.0 added tests/test_scanner.py, which does `from .test_tokens import
  # ...`, but the sdist ships no tests/__init__.py, so pytest imports the
  # module top-level and the relative import fails at collection. The git
  # repo has the file; the sdist dropped it. Restore it so the suite runs.
  postPatch = ''
    touch tests/__init__.py
  '';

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
