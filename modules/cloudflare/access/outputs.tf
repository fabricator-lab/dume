output "identity_provider_id" {
  description = "ID of the Google identity provider."
  value       = cloudflare_zero_trust_access_identity_provider.google.id
}

output "policy_id" {
  description = "ID of the reusable allowed-emails policy."
  value       = cloudflare_zero_trust_access_policy.allowed_emails.id
}

output "application_ids" {
  description = "Hostname -> Access application ID."
  value       = { for k, a in cloudflare_zero_trust_access_application.this : k => a.id }
}
