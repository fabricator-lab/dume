resource "bitwarden-secrets_secret" "static" {
  for_each = local.static_secret_projects

  project_id = local.project_ids[each.value]
  key        = each.key
  value      = var.secrets[each.key].value
  note       = var.secrets[each.key].note
}

# No `value` given, so the provider generates one.
resource "bitwarden-secrets_secret" "generated" {
  for_each = var.generated_secrets

  project_id      = local.project_ids[local.generated_secret_projects[each.key]]
  key             = each.key
  note            = each.value.note
  length          = each.value.length
  special         = each.value.special
  avoid_ambiguous = each.value.avoid_ambiguous
}
