{
  lib,
  buildPythonPackage,
  fetchPypi,
  setuptools,
  certifi,
  docstring-parser,
  google-api-core,
  google-auth,
  google-cloud-bigquery,
  google-cloud-resource-manager,
  google-cloud-storage,
  google-genai,
  packaging,
  proto-plus,
  protobuf,
  pydantic,
  typing-extensions,
}:

buildPythonPackage rec {
  pname = "google-cloud-aiplatform";
  version = "2.1.0";
  pyproject = true;

  src = fetchPypi {
    pname = "google_cloud_aiplatform";
    inherit version;
    hash = "sha256-lk7KFg1K9IouBLXuR2+004yEOI8jtEIOLHGzAVHWJb0=";
  };

  build-system = [ setuptools ];

  # Upstream caps protobuf below 7; the generated bindings this package ships
  # work fine against the runtime nixpkgs carries.
  pythonRelaxDeps = [ "protobuf" ];

  dependencies = [
    certifi
    docstring-parser
    google-api-core
    google-auth
    google-cloud-bigquery
    google-cloud-resource-manager
    google-cloud-storage
    google-genai
    packaging
    proto-plus
    protobuf
    pydantic
    typing-extensions
  ]
  ++ google-api-core.optional-dependencies.grpc;

  # The test suite talks to the live Vertex AI API.
  doCheck = false;

  pythonImportsCheck = [ "google.cloud.aiplatform" ];

  meta = {
    description = "Vertex AI API client library";
    homepage = "https://github.com/googleapis/python-aiplatform";
    license = lib.licenses.asl20;
    maintainers = [ ];
  };
}
