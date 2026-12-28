resource "bitwarden-secrets_secret" "static" {
  for_each = local.static_secret_projects

  project_id = local.project_ids[each.value]
  key        = each.key
  value      = var.secrets[each.key].value
  note       = var.secrets[each.key].note

  # Bitwarden rate-limits the API (429). With -parallelism=1 this pause runs before the
  # next secret is created. It does not run on update or plan.
  provisioner "local-exec" {
    command = "sleep ${var.create_delay_seconds}"
  }

  # Same pause before each delete. Destroy provisioners cannot read variables, so the
  # delay is fixed here.
  provisioner "local-exec" {
    when    = destroy
    command = "sleep 3"
  }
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

  # Bitwarden rate-limits the API (429). With -parallelism=1 this pause runs before the
  # next secret is created. It does not run on update or plan.
  provisioner "local-exec" {
    command = "sleep ${var.create_delay_seconds}"
  }

  # Same pause before each delete. Destroy provisioners cannot read variables, so the
  # delay is fixed here.
  provisioner "local-exec" {
    when    = destroy
    command = "sleep 3"
  }
}

# Created with a placeholder value; the real value is entered by hand in Bitwarden.
resource "bitwarden-secrets_secret" "placeholder" {
  for_each = var.placeholder_secrets

  project_id = local.project_ids[local.placeholder_secret_projects[each.key]]
  key        = each.key
  value      = each.value.placeholder
  note       = each.value.note

  lifecycle {
    # Keep the value entered in Bitwarden instead of resetting it to the placeholder.
    ignore_changes = [value]
  }

  # Bitwarden rate-limits the API (429). With -parallelism=1 this pause runs before the
  # next secret is created. It does not run on update or plan.
  provisioner "local-exec" {
    command = "sleep ${var.create_delay_seconds}"
  }

  # Same pause before each delete. Destroy provisioners cannot read variables, so the
  # delay is fixed here.
  provisioner "local-exec" {
    when    = destroy
    command = "sleep 3"
  }
}
