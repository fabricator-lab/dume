# Project lookup. The provider cannot create projects, so every project referenced by a
# secret must already exist. Secret resources live in secrets.tf.

locals {
  # Secret key -> project name. Project names aren't secret, so unwrap them from the
  # sensitive `secrets` variable (values stay sensitive).
  static_secret_projects = {
    for k in nonsensitive(keys(var.secrets)) :
    k => nonsensitive(coalesce(var.secrets[k].project, var.default_project))
  }
  generated_secret_projects = {
    for k, v in var.generated_secrets : k => coalesce(v.project, var.default_project)
  }
  placeholder_secret_projects = {
    for k, v in var.placeholder_secrets : k => coalesce(v.project, var.default_project)
  }

  required_projects = toset(concat(
    values(local.static_secret_projects),
    values(local.generated_secret_projects),
    values(local.placeholder_secret_projects),
  ))

  # The provider returns null (not []) when the machine account can see no projects.
  # Grouping (`...`) tolerates duplicate names elsewhere; the postcondition on the data
  # source below guarantees the ones we use are unique.
  projects_by_name = {
    for p in coalesce(data.bitwarden-secrets_projects.all.projects, []) : p.name => p.id...
  }

  project_ids = { for name in local.required_projects : name => local.projects_by_name[name][0] }
}

data "bitwarden-secrets_projects" "all" {
  lifecycle {
    # Fail at plan time if a referenced project is missing, not visible to the machine
    # account, or ambiguous (two projects with the same name).
    postcondition {
      condition = alltrue([
        for name in local.required_projects :
        length([for p in coalesce(self.projects, []) : p if p.name == name]) == 1
      ])
      error_message = "Each referenced Bitwarden project must exist exactly once and be visible to the machine account. Missing or ambiguous: ${join(", ", [for name in local.required_projects : name if length([for p in coalesce(self.projects, []) : p if p.name == name]) != 1])}."
    }
  }
}
