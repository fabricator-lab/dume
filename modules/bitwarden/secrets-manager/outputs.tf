output "project_ids" {
  description = "Project name -> project ID, for every project referenced by a secret."
  value       = local.project_ids
}

output "secret_ids" {
  description = "Secret key -> secret ID."
  value = merge(
    { for k, s in bitwarden-secrets_secret.static : k => s.id },
    { for k, s in bitwarden-secrets_secret.generated : k => s.id },
    { for k, s in bitwarden-secrets_secret.placeholder : k => s.id },
  )
}

output "read_secret_values" {
  description = "Secret key -> value, for every secret in read_secrets."
  value       = { for k, s in data.bitwarden-secrets_secret.read : k => s.value }
  sensitive   = true
}
