include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "provider" {
  path = "${get_repo_root()}/live/_providers/cloudflare.hcl"
}

terraform {
  source = "${get_repo_root()}/modules/cloudflare/access"
}

# Google OAuth client credentials are stored by hand in Bitwarden and read by that unit.
dependency "bitwarden" {
  config_path = "../../bitwarden/secrets-manager"

  mock_outputs = {
    read_secret_values = {
      "google-oauth-client-id"     = "mock-client-id"
      "google-oauth-client-secret" = "mock-client-secret"
    }
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
  # Fill in read_secret_values if the Bitwarden unit's state predates it.
  mock_outputs_merge_strategy_with_state = "shallow"
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

inputs = {
  account_id = local.env.cloudflare_account_id

  google_client_id     = dependency.bitwarden.outputs.read_secret_values["google-oauth-client-id"]
  google_client_secret = dependency.bitwarden.outputs.read_secret_values["google-oauth-client-secret"]

  allowed_emails = [
    "dongocson.work@gmail.com",
  ]

  applications = {
    # "grafana.example.com" = { name = "Grafana" }
  }
}
