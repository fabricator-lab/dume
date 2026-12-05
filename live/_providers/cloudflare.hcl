# Include from units that talk to Cloudflare.
# Auth: export CLOUDFLARE_API_TOKEN
#   (needs Account > Cloudflare Tunnel: Edit, Account > Access: Apps and Policies: Edit,
#    Account > Access: Organizations, Identity Providers, and Groups: Edit, Zone > DNS: Edit)
generate "provider_cloudflare" {
  path      = "provider_cloudflare.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "cloudflare" {}
  EOF
}
