variable "account_id" {
  description = "Cloudflare account ID."
  type        = string
}

variable "zone_id" {
  description = "Zone ID where CNAME records for ingress hostnames are created."
  type        = string
}

variable "name" {
  description = "Tunnel name."
  type        = string
}

variable "ingress" {
  description = "Hostname -> origin service map."
  type = map(object({
    service       = string
    no_tls_verify = optional(bool, false)
  }))
  default = {}
}
