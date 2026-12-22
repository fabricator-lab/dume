output "id" {
  description = "Tunnel ID."
  value       = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

output "cname_target" {
  description = "CNAME target for routing additional records to this tunnel."
  value       = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
}

output "hostnames" {
  description = "Hostnames routed through the tunnel."
  value       = keys(var.ingress)
}

output "token" {
  description = "Connector token for `cloudflared tunnel run --token`."
  value       = data.cloudflare_zero_trust_tunnel_cloudflared_token.this.token
  sensitive   = true
}

output "tunnel_secret" {
  description = "Base64 tunnel secret, for a cloudflared credentials file (TunnelSecret)."
  value       = random_bytes.tunnel_secret.base64
  sensitive   = true
}
