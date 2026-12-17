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

variable "placeholder_secrets" {
  description = <<-EOT
    Secrets whose real values are entered by hand in Bitwarden after creation: key ->
    note/project/placeholder. Each is created with `placeholder` as its value, and Terraform
    then ignores value changes, so whatever is entered later is never overwritten.
  EOT
  type = map(object({
    placeholder = optional(string, "TBD")
    note        = optional(string, "")
    project     = optional(string)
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

variable "create_delay_seconds" {
  description = <<-EOT
    Seconds to wait after creating each secret, to stay under Bitwarden's API rate limit.
    Only spaces creations out when Terraform runs with -parallelism=1.
  EOT
  type        = number
  default     = 0

  validation {
    condition     = var.create_delay_seconds >= 0
    error_message = "create_delay_seconds must be zero or more."
  }
}
