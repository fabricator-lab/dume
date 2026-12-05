# Replacing the secret replaces the tunnel: new ID, new connector token, ingress down.
resource "random_bytes" "tunnel_secret" {
  length = 32

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "this" {
  account_id    = var.account_id
  name          = var.name
  config_src    = "cloudflare" # remotely-managed: ingress lives in Cloudflare, not on the connector
  tunnel_secret = random_bytes.tunnel_secret.base64

  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "this" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.this.id

  config = {
    ingress = concat(
      [
        for hostname, rule in var.ingress : {
          hostname = hostname
          service  = rule.service
          origin_request = {
            no_tls_verify = rule.no_tls_verify
          }
        }
      ],
      # Catch-all rule is mandatory and must be last.
      [{ hostname = null, service = "http_status:404", origin_request = null }],
    )
  }
}

resource "cloudflare_dns_record" "ingress" {
  for_each = var.ingress

  zone_id = var.zone_id
  name    = each.key
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1 # automatic
  comment = "Managed by Terraform: tunnel ${var.name}"
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "this" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.this.id
}
