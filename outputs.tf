# ---------------------------------------------------------------------------
# Outputs — what you'll want after `terraform apply` to reach the VM.
# Run `terraform output <name>` to print a single value; sensitive outputs
# require `terraform output -raw <name>`.
# ---------------------------------------------------------------------------

output "instance_name" {
  value       = module.fortimanager.instance_name
  description = "Name of the FortiManager VM."
}

output "instance_id" {
  value       = module.fortimanager.instance_id
  description = "GCP instance id. This is the default admin password if admin_password was not set."
}

output "public_ip" {
  value       = module.fortimanager.public_ips[0]
  description = "Public IP of the FortiManager VM (port 1)."
}

output "private_ip" {
  value       = module.fortimanager.private_ips[0]
  description = "Private IP of the FortiManager VM (port 1)."
}

output "default_password" {
  value       = module.fortimanager.default_password
  description = "Admin password (the value you set, or the instance id if unset)."
  sensitive   = true
}

output "image_source" {
  value       = module.fortimanager.image_source
  description = "Resolved source image URL used for the VM."
}

output "gui_url" {
  value       = "https://${module.fortimanager.public_ips[0]}"
  description = "FortiManager web GUI URL. Allow 5-10 minutes post-apply for first boot and licensing."
}
