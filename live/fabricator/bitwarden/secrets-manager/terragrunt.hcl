include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "provider" {
  path = "${get_repo_root()}/live/_providers/bitwarden.hcl"
}

terraform {
  source = "${get_repo_root()}/modules/bitwarden/secrets-manager"
}

dependency "tunnel" {
  config_path = "../../cloudflare/tunnel"

  mock_outputs = {
    id    = "00000000-0000-0000-0000-000000000000"
    token = "mock-token"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

inputs = {
  # Secrets go here unless they set `project`.
  default_project = local.env.bitwarden_default_project

  # Consumed by cloudflared on fabricator: `cloudflared tunnel run --token <value>`.
  secrets = {
    "cloudflare-tunnel-token-${local.env.environment}" = {
      value = dependency.tunnel.outputs.token
      note  = "Managed by Terragrunt (dume). cloudflared connector token."
    }
  }

  generated_secrets = {
    # "grafana-admin-password" = { length = 32, note = "Grafana admin user" }
    # "app-db-password"        = { length = 40, project = "apps" } # another project
  }

  # Existing secrets created by hand, exposed to other units as `read_secret_values`.
  read_secrets = [
    # Google OAuth client used as the Cloudflare Access identity provider (cloudflare/access).
    "google-oauth-client-id",
    "google-oauth-client-secret",
  ]
}
