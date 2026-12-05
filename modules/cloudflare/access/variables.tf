variable "account_id" {
  description = "Cloudflare account ID."
  type        = string
}

variable "google_client_id" {
  description = "OAuth client ID of the Google Cloud OAuth client (Web application)."
  type        = string
  sensitive   = true
}

variable "google_client_secret" {
  description = "OAuth client secret of the Google Cloud OAuth client."
  type        = string
  sensitive   = true
}

variable "identity_provider_name" {
  description = "Name shown on the Cloudflare Access login page."
  type        = string
  default     = "Google"
}

variable "allowed_emails" {
  description = "Google account emails allowed through the default Access policy."
  type        = set(string)
  default     = []
}

variable "session_duration" {
  description = "How long an Access session lasts before signing in again."
  type        = string
  default     = "24h"
}

variable "applications" {
  description = <<-EOT
    Hostnames to protect with Access: hostname -> app settings. Every app uses Google sign-in
    and the allowed_emails policy.
    Example: { "grafana.example.com" = { name = "Grafana" } }
  EOT
  type = map(object({
    name             = string
    session_duration = optional(string)
  }))
  default = {}
}
