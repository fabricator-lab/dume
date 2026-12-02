variable "default_project" {
  description = <<-EOT
    Project for secrets that don't set `project`. Projects must already exist: the provider
    cannot create them. Create them in the Bitwarden UI and give the machine account
    Read & Write access.
  EOT
  type        = string
}

variable "secrets" {
  description = "Static secrets to store: key -> value/note/project (project defaults to default_project)."
  type = map(object({
    value   = string
    note    = optional(string, "")
    project = optional(string)
  }))
  default   = {}
  sensitive = true
}

variable "generated_secrets" {
  description = "Secrets whose values the Bitwarden provider generates: key -> generator options/note/project."
  type = map(object({
    length          = optional(number, 32)
    special         = optional(bool, false)
    avoid_ambiguous = optional(bool, false)
    note            = optional(string, "")
    project         = optional(string)
  }))
  default = {}
}

variable "read_secrets" {
  description = <<-EOT
    Names (keys) of existing secrets, created outside Terraform, to read and expose through
    the `read_secret_values` output, e.g. OAuth client credentials for other units.
  EOT
  type        = set(string)
  default     = []
}
