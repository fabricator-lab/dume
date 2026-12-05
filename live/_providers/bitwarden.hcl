# Include from units that talk to Bitwarden Secrets Manager.
# Auth: export BW_ACCESS_TOKEN (machine account) and BW_ORGANIZATION_ID
locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

generate "provider_bitwarden" {
  path      = "provider_bitwarden.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "bitwarden-secrets" {
      api_url      = "${local.env.locals.bitwarden_api_url}"
      identity_url = "${local.env.locals.bitwarden_identity_url}"
    }
  EOF
}
