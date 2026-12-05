resource "cloudflare_zero_trust_access_application" "this" {
  for_each = var.applications

  account_id       = var.account_id
  name             = each.value.name
  type             = "self_hosted"
  domain           = each.key
  session_duration = coalesce(each.value.session_duration, var.session_duration)

  # Google is the only sign-in option, so skip the provider picker.
  allowed_idps              = [cloudflare_zero_trust_access_identity_provider.google.id]
  auto_redirect_to_identity = true

  policies = [{
    id         = cloudflare_zero_trust_access_policy.allowed_emails.id
    precedence = 1
  }]
}
