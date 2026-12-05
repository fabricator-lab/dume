# Existing secrets managed outside Terraform (e.g. created by hand in the Bitwarden UI),
# read by name so other units can use them through dependency outputs.

data "bitwarden-secrets_list_secrets" "all" {
  lifecycle {
    postcondition {
      condition = alltrue([
        for key in var.read_secrets :
        length([for s in coalesce(self.secrets, []) : s if s.key == key]) == 1
      ])
      error_message = "Each secret in read_secrets must exist exactly once and be visible to the machine account. Missing or ambiguous: ${join(", ", [for key in var.read_secrets : key if length([for s in coalesce(self.secrets, []) : s if s.key == key]) != 1])}."
    }
  }
}

data "bitwarden-secrets_secret" "read" {
  for_each = var.read_secrets

  id = one([for s in coalesce(data.bitwarden-secrets_list_secrets.all.secrets, []) : s.id if s.key == each.key])
}
