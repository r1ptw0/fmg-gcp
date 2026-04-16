# Terraform and provider version pins.
# The google provider range mirrors the upstream Fortinet modules'
# constraint (>= 5.0, < 8.0) so module resolution stays compatible.
terraform {
  required_version = ">= 1.3.0, < 2.0.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 5.0, < 8.0"
    }
  }
}
