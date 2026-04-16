# ---------------------------------------------------------------------------
# FortiManager-VM BYOL on GCP
#
# Topology: one VPC, one subnet, one Compute Engine VM with a public IP
# providing bidirectional Internet access via GCP's default Internet gateway.
# Egress to 0.0.0.0/0 is enabled by default in any GCP network; ingress is
# governed by the firewall rules below.
#
# Upstream modules (pinned for reproducibility):
#   - fortinetdev/cloud-modules/google//modules/gcp/vpc
#   - fortinetdev/cloud-modules/google//modules/fortinet/generic_vm_standalone
# ---------------------------------------------------------------------------

locals {
  # Single source of truth for all derived names. Keeping them as locals
  # avoids drift between the VPC module and the VM module.
  network_name = "${var.prefix}-vpc"
  subnet_name  = "${var.prefix}-subnet"
  network_tag  = "${var.prefix}-vm" # target tag on firewall rules + VM
}

# ---- VPC + subnet + firewall --------------------------------------------
# The upstream vpc module creates a custom-mode VPC (auto_create_subnetworks
# disabled), one subnet per entry in `subnets`, and one firewall rule per
# entry in `firewall_rules`. Default egress (allow all) is left in place.
module "vpc" {
  source  = "fortinetdev/cloud-modules/google//modules/gcp/vpc"
  version = "1.4.3"

  network_name = local.network_name

  subnets = [
    {
      name          = local.subnet_name
      region        = var.region
      ip_cidr_range = var.subnet_cidr
    },
  ]

  firewall_rules = [
    # Admin-plane: GUI (HTTPS) + SSH from the operator network(s).
    {
      name          = "${var.prefix}-allow-mgmt"
      description   = "Admin HTTPS/SSH to FortiManager"
      source_ranges = var.mgmt_source_ranges
      target_tags   = [local.network_tag]
      allow = [
        {
          protocol = "tcp"
          ports    = ["22", "443"]
        },
      ]
    },
    # FGFM: the TCP 541 protocol that managed FortiGates use to register
    # with, and receive policy pushes from, FortiManager.
    {
      name          = "${var.prefix}-allow-fgfm"
      description   = "FGFM (TCP 541) from managed FortiGates"
      source_ranges = var.fgfm_source_ranges
      target_tags   = [local.network_tag]
      allow = [
        {
          protocol = "tcp"
          ports    = ["541"]
        },
      ]
    },
    # ICMP for reachability / MTU discovery. Scoped to admin CIDRs only.
    {
      name          = "${var.prefix}-allow-icmp"
      description   = "ICMP to FortiManager"
      source_ranges = var.mgmt_source_ranges
      target_tags   = [local.network_tag]
      allow = [
        {
          protocol = "icmp"
        },
      ]
    },
  ]
}

# ---- FortiManager VM -----------------------------------------------------
# generic_vm_standalone is Fortinet's single-VM module. It resolves the
# image from image_lookup.json using (product, version), renders the
# bootstrap template, and creates the compute instance + any extra disks.
module "fortimanager" {
  source  = "fortinetdev/cloud-modules/google//modules/fortinet/generic_vm_standalone"
  version = "1.4.3"

  prefix       = var.prefix
  hostname     = var.hostname
  password     = var.admin_password # empty => instance_id becomes the password
  region       = var.region
  zone         = var.zone
  machine_type = var.machine_type

  # FortiManager is BYOL-only on GCP, so no `lic` / `arch` fields needed.
  image = {
    product = "fortimanager"
    version = var.fmg_image_version
  }

  # The module accepts either a license file OR a FortiFlex token. Setting
  # both is harmless but redundant — the license file wins.
  license = {
    license_file    = var.license_file
    fortiflex_token = var.fortiflex_token
  }

  # Conditional additional disk for FortiManager logs/data. Set
  # log_disk_size_gb = 0 in tfvars to skip.
  disks = var.log_disk_size_gb > 0 ? [
    {
      name = "${var.prefix}-logdisk"
      size = var.log_disk_size_gb
      type = var.log_disk_type
    },
  ] : []

  # Single NIC on our subnet with a public IP so the VM can reach and be
  # reached by the Internet. GCP auto-creates an ephemeral external IP
  # because `public_ip` is not pinned.
  network_interfaces = [
    {
      subnet_name   = local.subnet_name
      has_public_ip = true
    },
  ]

  # Tag used by the firewall rules above to target this VM specifically.
  network_tags = [local.network_tag]

  # depends_on makes the subnet lookup inside the VM module wait for the
  # VPC module's resources to exist.
  depends_on = [module.vpc]
}
