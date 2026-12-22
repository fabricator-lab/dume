include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "provider" {
  path = "${get_repo_root()}/live/_providers/cloudflare.hcl"
}

terraform {
  source = "${get_repo_root()}/modules/cloudflare/tunnel"
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

inputs = {
  account_id = local.env.cloudflare_account_id
  zone_id    = local.env.cloudflare_zone_id
  name       = "${local.env.environment}-tunnel"

  ingress = {
    # "grafana.example.com" = { service = "http://grafana.monitoring.svc.cluster.local:3000" }
    # "proxmox.example.com" = { service = "https://10.0.0.10:8006", no_tls_verify = true }
  }
}
