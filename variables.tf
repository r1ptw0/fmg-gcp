# ---------------------------------------------------------------------------
# Input variables for the FortiManager-VM BYOL deployment.
# All values are overridable via terraform.tfvars (see terraform.tfvars.example).
# ---------------------------------------------------------------------------

# ---- GCP placement -------------------------------------------------------

variable "project_id" {
  type        = string
  description = "GCP project ID where the FortiManager VM and network will be deployed."
}

variable "region" {
  type        = string
  default     = "us-central1"
  description = "GCP region for the VPC subnet and VM."
}

variable "zone" {
  type        = string
  default     = "us-central1-a"
  description = "GCP zone for the VM. Must be inside var.region."
}

# ---- Naming --------------------------------------------------------------

variable "prefix" {
  type        = string
  default     = "fmg"
  description = "Prefix applied to all resources (VPC, subnet, firewall rules, VM, disks)."
  # Matches the upstream module's own constraint so failures surface here first.
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.prefix))
    error_message = "prefix must start with a lowercase letter and contain only lowercase letters, numbers, and hyphens."
  }
}

variable "hostname" {
  type        = string
  default     = "fortimanager"
  description = "Hostname set inside the FortiManager VM (via bootstrap)."
}

# ---- VM sizing -----------------------------------------------------------

variable "machine_type" {
  type        = string
  default     = "n1-standard-4"
  description = <<-EOT
    Compute machine type for the FortiManager VM.
    FortiManager-VM minimum is 4 vCPU / 8 GB RAM; n1-standard-4 is the reference
    shape used in the upstream docs. Bump to n2-standard-8 or similar for
    production workloads managing many FortiGates.
  EOT
}

# ---- Networking ----------------------------------------------------------

variable "subnet_cidr" {
  type        = string
  default     = "10.10.0.0/24"
  description = "CIDR of the single subnet the FortiManager VM attaches to."
}

variable "mgmt_source_ranges" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = <<-EOT
    Source CIDRs allowed to reach the FortiManager public IP on management
    ports (TCP 22 / 443) and ICMP. **Narrow this to your admin IPs** before
    applying in anything resembling production — the default 0.0.0.0/0 is
    only there so first-time users can reach the GUI.
  EOT
}

variable "fgfm_source_ranges" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = <<-EOT
    Source CIDRs allowed to reach FortiManager on TCP 541 (FGFM), used by
    managed FortiGates to register. Restrict to the public egress IPs of
    your FortiGates where possible.
  EOT
}

# ---- Image ---------------------------------------------------------------

variable "fmg_image_version" {
  type        = string
  default     = "7.6.5"
  description = <<-EOT
    FortiManager version to deploy. FortiManager is BYOL-only on GCP.
    Valid values are the keys under "fortimanager" in:
    https://github.com/fortinetdev/terraform-google-cloud-modules/blob/main/modules/fortinet/generic_vm_standalone/image_lookup.json
  EOT
}

# ---- Credentials / licensing --------------------------------------------

variable "admin_password" {
  type        = string
  default     = ""
  sensitive   = true
  description = <<-EOT
    FortiManager admin password. If left empty, the GCP instance id becomes
    the default password (retrieve it via the `instance_id` output and log
    in, then change it immediately).
  EOT
}

# Exactly one of license_file / fortiflex_token should be set for BYOL activation.
# The upstream module tolerates both empty (the VM boots unlicensed and is
# activated manually), but this README/flow assumes one is provided.
variable "license_file" {
  type        = string
  default     = ""
  description = "Path (on the machine running `terraform apply`) to a FortiManager BYOL .lic file."
}

variable "fortiflex_token" {
  type        = string
  default     = ""
  sensitive   = true
  description = "FortiFlex token used to activate the VM at first boot. Mutually exclusive with license_file."
}

# ---- Log / data disk -----------------------------------------------------

variable "log_disk_size_gb" {
  type        = number
  default     = 80
  description = "Size in GB of the additional disk attached for FortiManager logs/data. Set to 0 to skip."
}

variable "log_disk_type" {
  type        = string
  default     = "pd-balanced"
  description = "Disk type for the additional data disk (pd-standard, pd-balanced, pd-ssd)."
}
