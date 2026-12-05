# Google (personal accounts) as an OIDC identity provider for Cloudflare Access.
# The OAuth client itself is created by hand in Google Cloud: Google has no API for it.
resource "cloudflare_zero_trust_access_identity_provider" "google" {
  account_id = var.account_id
  name       = var.identity_provider_name
  type       = "google"

  config = {
    client_id     = var.google_client_id
    client_secret = var.google_client_secret
  }
}

# Reusable policy: allow the listed Google accounts.
resource "cloudflare_zero_trust_access_policy" "allowed_emails" {
  account_id       = var.account_id
  name             = "Allow listed Google accounts"
  decision         = "allow"
  session_duration = var.session_duration

  include = [for email in var.allowed_emails : { email = { email = email } }]

  lifecycle {
    precondition {
      condition     = length(var.allowed_emails) > 0
      error_message = "allowed_emails must contain at least one email, or nobody can sign in."
    }
  }
}
