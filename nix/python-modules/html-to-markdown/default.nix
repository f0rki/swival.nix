{
  lib,
  stdenv,
  buildPythonPackage,
  fetchPypi,
  rustPlatform,
  cacert,
  cargo,
  rustc,
  python,
}:

let
  pname = "html-to-markdown";
  version = "4.1.0";

  src = fetchPypi {
    pname = "html_to_markdown";
    inherit version;
    hash = "sha256-kThHTaryVf87BW9rryIXyitkSpmzdwb8zYm3akr+MeA=";
  };

  # The sdist ships a Cargo.lock that is missing both the crate the extension
  # module wraps (`html-to-markdown-rs`, published separately to crates.io)
  # and the member crate itself (`html-to-markdown-py`), so it cannot be
  # resolved offline. Complete the lock and vendor in one fixed-output
  # derivation, then feed both back into the real build.
  cargoVendor = stdenv.mkDerivation {
    name = "${pname}-${version}-cargo-vendor";
    inherit src;

    nativeBuildInputs = [
      cargo
      cacert
    ];

    impureEnvVars = lib.fetchers.proxyImpureEnvVars;

    dontConfigure = true;
    dontFixup = true;

    buildPhase = ''
      runHook preBuild

      export HOME=$TMPDIR
      export CARGO_HOME=$TMPDIR/cargo

      cp crates/html-to-markdown-py/Cargo.lock Cargo.lock

      # Not `--locked`: cargo has to add the missing entries. It keeps every
      # other pin from the shipped lock, and the output hash below covers the
      # completed lock together with the vendor tree.
      cargo vendor "$TMPDIR/vendor"

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      cp -r "$TMPDIR/vendor" $out/vendor
      cp Cargo.lock $out/Cargo.lock

      runHook postInstall
    '';

    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = "sha256-VQ8tIjJ8yBegNbui7OT1YiF6WJCtpRJ1KRTkrJugXA8=";
  };
in
buildPythonPackage {
  inherit pname version src;
  pyproject = true;

  # maturin resolves the workspace root from `manifest-path`, i.e. the sdist
  # root, but the sdist only ships the lock next to the member crate.
  postPatch = ''
    cp ${cargoVendor}/Cargo.lock Cargo.lock
    chmod u+w Cargo.lock

    mkdir -p .cargo
    cat >> .cargo/config.toml <<EOF
    [source.crates-io]
    replace-with = "vendored-sources"

    [source.vendored-sources]
    directory = "${cargoVendor}/vendor"
    EOF
  '';

  build-system = [
    rustPlatform.maturinBuildHook
    cargo
    rustc
  ];

  # The sdist ships the Rust crate and the Python wrapper but no test suite,
  # so exercise the compiled extension directly.
  checkPhase = ''
    runHook preCheck
    # Run outside the source tree, where the pure-Python half of the package
    # would shadow the installed one and hide the compiled extension.
    (cd "$TMPDIR" && ${python.interpreter} -c 'from html_to_markdown import convert; assert convert("<h1>hi</h1>").content.strip() == "# hi"')
    runHook postCheck
  '';

  pythonImportsCheck = [ "html_to_markdown" ];

  meta = {
    description = "High-performance HTML to Markdown converter";
    homepage = "https://github.com/xberg-io/html-to-markdown";
    license = lib.licenses.mit;
    maintainers = [ ];
  };
}
