# Non-secret, environment-wide settings, read by root.hcl and each unit.
locals {
  environment = "fabricator"

  cloudflare_account_id = "95f2a925f8d543b0a0ea5ebfff502294"
  cloudflare_zone_id    = "7b086f47c4cd61f429c4d30a05095387"

  bitwarden_api_url         = "https://api.bitwarden.com"
  bitwarden_identity_url    = "https://identity.bitwarden.com"
  bitwarden_default_project = "fabricator"
}
