# Google Cloud provider configuration.
# Credentials are resolved from Application Default Credentials (ADC)
# — run `gcloud auth application-default login` locally, or rely on
# a service-account key via GOOGLE_APPLICATION_CREDENTIALS.
# The project / region / zone come from tfvars so the code stays reusable.
provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}
