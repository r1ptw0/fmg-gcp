# fmg-gcp — FortiManager-VM (BYOL) on Google Cloud

Minimal, opinionated Terraform to stand up a **single BYOL FortiManager-VM** on GCP, with its **own VPC, one subnet, a public IP**, and a small firewall allow-list. Everything is self-contained — the two supporting modules (`gcp/vpc` and `fortinet/generic_vm_standalone`) are **vendored locally** under [`./modules`](./modules) as verbatim copies of [`fortinetdev/terraform-google-cloud-modules`](https://github.com/fortinetdev/terraform-google-cloud-modules)`@1.4.3`. No remote module fetch at `terraform init`.

```
        Internet
           │
           │  (ephemeral public IP)
           ▼
  ┌──────────────────────┐
  │ FortiManager-VM BYOL │  n1-standard-4 · 7.6.5 · +80 GB log disk
  │  port1  10.10.0.x    │
  └──────────┬───────────┘
             │
      ┌──────┴──────┐
      │  fmg-subnet │  10.10.0.0/24 (us-central1)
      └──────┬──────┘
             │
      ┌──────┴──────┐
      │   fmg-vpc   │  custom-mode VPC
      └─────────────┘
```

## What gets created

| Resource | Notes |
| --- | --- |
| `google_compute_network` | Custom-mode VPC, name `<prefix>-vpc` |
| `google_compute_subnetwork` | One subnet in `var.region`, CIDR from `var.subnet_cidr` |
| `google_compute_firewall` × 3 | `allow-mgmt` (22, 443), `allow-fgfm` (541), `allow-icmp` — all target-tagged |
| `google_compute_disk` | Optional log/data disk (`var.log_disk_size_gb`, default 80 GB) |
| `google_compute_instance` | FortiManager-VM with one NIC + ephemeral external IP, `can_ip_forward = true` |

Egress to `0.0.0.0/0` is covered by GCP's implicit default egress allow rule — no extra rule needed.

## Prerequisites

- **Terraform** ≥ 1.3
- **gcloud CLI** authenticated with ADC:
  ```bash
  gcloud auth application-default login
  gcloud config set project <YOUR_PROJECT_ID>
  ```
  Or set `GOOGLE_APPLICATION_CREDENTIALS` to a service account key JSON.
- A GCP project with the **Compute Engine API** enabled:
  ```bash
  gcloud services enable compute.googleapis.com
  ```
- A **FortiManager BYOL license** — either
  - a `.lic` file from the Fortinet support portal, **or**
  - a **FortiFlex** token.
- Accepted terms for Fortinet's GCP images (one-time, per project). The image lives in the public `fortigcp-project-001` project; if your org has an Image-policy, allow that project.

## Quick start

```bash
git clone https://github.com/r1ptw0/fmg-gcp.git
cd fmg-gcp

cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — set project_id, license_file (or fortiflex_token),
# and tighten mgmt_source_ranges / fgfm_source_ranges.

terraform init
terraform plan
terraform apply
```

After apply succeeds, the VM still needs **5–10 minutes** to finish first boot and license activation. Then:

```bash
terraform output gui_url               # https://<public-ip>
terraform output -raw default_password # only needed if you left admin_password empty
```

Browse to the URL, log in as `admin` / `<default_password>`, and change the password immediately.

## Inputs

All variables are documented inline in [`variables.tf`](./variables.tf). The most important ones:

| Variable | Default | Description |
| --- | --- | --- |
| `project_id` | — (required) | GCP project to deploy into |
| `region` / `zone` | `us-central1` / `us-central1-a` | Where the subnet + VM live |
| `prefix` | `fmg` | Prefix for every resource name |
| `machine_type` | `n1-standard-4` | 4 vCPU / 15 GB — the reference shape |
| `subnet_cidr` | `10.10.0.0/24` | Subnet range |
| `fmg_image_version` | `7.6.5` | Any version listed in the upstream [`image_lookup.json`](https://github.com/fortinetdev/terraform-google-cloud-modules/blob/main/modules/fortinet/generic_vm_standalone/image_lookup.json) under `fortimanager` |
| `admin_password` | `""` | Blank → instance id is the first-login password |
| `license_file` | `""` | Local path to `.lic` — **mutually exclusive** with `fortiflex_token` |
| `fortiflex_token` | `""` | FortiFlex activation token |
| `log_disk_size_gb` | `80` | Extra persistent disk for logs/data; `0` skips it |
| `mgmt_source_ranges` | `["0.0.0.0/0"]` | **Narrow before prod** — 22/443/ICMP |
| `fgfm_source_ranges` | `["0.0.0.0/0"]` | **Narrow before prod** — TCP 541 |

## Outputs

| Output | Purpose |
| --- | --- |
| `public_ip` | FortiManager's external IP |
| `private_ip` | NIC's internal IP |
| `gui_url` | Click-through URL for the web GUI |
| `instance_name` / `instance_id` | GCE identifiers; `instance_id` doubles as the default password |
| `default_password` (sensitive) | Either your `admin_password` or the instance id |
| `image_source` | Resolved image path used to boot the VM |

## Security notes

- **Management exposure.** The defaults open 22/443 to `0.0.0.0/0` so the first apply "just works." Before using this for anything real, set `mgmt_source_ranges` to your corporate egress IPs and `fgfm_source_ranges` to the public IPs of the FortiGates that will register. Both are plain CIDR lists — use `/32`s freely.
- **Secrets hygiene.** `terraform.tfvars`, `*.tfstate`, and `*.lic` are all `.gitignore`'d. If you ever paste a FortiFlex token into a tfvars file, **do not** commit it — rotate the token if it lands in git history.
- **State.** Local state is fine for a lab. For any shared use, back it with a [GCS backend](https://developer.hashicorp.com/terraform/language/settings/backends/gcs) so secrets in state aren't on someone's laptop.
- **Public IP.** The NIC gets an ephemeral external address. If you want a stable address, reserve a `google_compute_address` and wire it through the module's `public_ip` field (the upstream module supports it via `network_interfaces[*].public_ip`).
- **Shielded VM / OS login.** Not enabled. FortiManager is an appliance image; the upstream module intentionally keeps shielded-VM off for non-AIOps/Guest products.

## FortiManager licensing

You need **exactly one** of:

```hcl
license_file = "/absolute/path/to/fortimanager.lic"
```

or

```hcl
fortiflex_token = "XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX"
```

The upstream bootstrap template reads the file from disk at plan/apply time and passes it via the GCE `license` metadata key. The FortiFlex token, if set, is executed by the FMG at first boot and triggers a reboot once activation completes — that's normal.

## Choosing a FortiManager version

`var.fmg_image_version` accepts any key under `"fortimanager"` in the upstream [`image_lookup.json`](https://github.com/fortinetdev/terraform-google-cloud-modules/blob/main/modules/fortinet/generic_vm_standalone/image_lookup.json). Recent BYOL choices:

| Version | Image |
| --- | --- |
| `7.6.5` (default) | `fortinet-fmg-765-20251217-001-w-license` |
| `7.4.8` | `fortinet-fmg-748-20251003-001-w-license` |
| `7.2.11` | `fortinet-fmg-7211-20250911-001-w-license` |
| `7.0.15` | `fortinet-fmg-7015-20251110-001-w-license` |

## Upgrading / changing the image

Changing `fmg_image_version` will force VM recreation (boot-disk change). Export your FortiManager config first (**System Settings → Dashboard → System Information → System Configuration → Backup**), then `terraform apply` and restore into the new VM.

## Destroy

```bash
terraform destroy
```

Double-check that you've backed up any FortiManager configuration / ADOM data first; the persistent log disk is deleted alongside the VM.

## Repo layout

```
.
├── main.tf                  # VPC + FortiManager module wiring (local sources)
├── variables.tf             # All inputs + documentation
├── outputs.tf               # Post-apply outputs (IP, GUI URL, password)
├── providers.tf             # google provider block
├── versions.tf              # Terraform + provider version constraints
├── terraform.tfvars.example # Copy → terraform.tfvars; gitignored once populated
├── modules/
│   ├── gcp/vpc/                           # Vendored: VPC + subnet + firewall
│   └── fortinet/generic_vm_standalone/    # Vendored: Forti VM + bootstrap
├── LICENSE                  # Apache-2.0 (inherited from vendored modules)
├── NOTICE                   # Attribution for the vendored modules
├── .gitignore               # State, tfvars, licenses, keys — never committed
└── README.md
```

### Vendored modules

`modules/gcp/vpc/` and `modules/fortinet/generic_vm_standalone/` are straight copies of the corresponding directories in [`fortinetdev/terraform-google-cloud-modules`](https://github.com/fortinetdev/terraform-google-cloud-modules) at tag `1.4.3`. Keeping them vendored means:

- `terraform init` downloads only providers, not modules — no registry outage can block a deploy.
- The exact module code you're deploying is reviewable in this repo's git history.
- The upstream image catalogue (`modules/fortinet/generic_vm_standalone/image_lookup.json`) is retained in full, so switching `fmg_image_version` — or repurposing the VM module for another Fortinet product — works offline.

To refresh the vendored copies from upstream:

```bash
git clone --depth 1 --branch v1.4.3 \
  https://github.com/fortinetdev/terraform-google-cloud-modules /tmp/upstream
rsync -a --delete /tmp/upstream/modules/gcp/vpc/ ./modules/gcp/vpc/
rsync -a --delete /tmp/upstream/modules/fortinet/generic_vm_standalone/ \
  ./modules/fortinet/generic_vm_standalone/
```

## References

- Upstream modules: <https://github.com/fortinetdev/terraform-google-cloud-modules>
- `generic_vm_standalone` docs: <https://github.com/fortinetdev/terraform-google-cloud-modules/blob/main/docs/module_generic_vm_standalone.md>
- Image list: <https://github.com/fortinetdev/terraform-google-cloud-modules/blob/main/docs/guide_image.md>
- FortiManager-VM install guide: <https://docs.fortinet.com/product/fortimanager>

## License

Apache-2.0 — see [`LICENSE`](./LICENSE) and [`NOTICE`](./NOTICE) (inherited from the upstream Fortinet modules vendored under `./modules`).
