# Root Terragrunt config, included by every unit under live/.

terraform_binary = "terraform"

# Keep in sync with .terraform-version and TF_VERSION / TG_VERSION in .github/workflows.
terraform_version_constraint  = "~> 1.17.0"
terragrunt_version_constraint = "~> 1.2.3"

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl"))

  state_bucket = "fabricator-terraform-state"
}

# State lives in Cloudflare R2 through its S3-compatible API.
# Credentials come from an R2 API token, exported as:
#   AWS_ACCESS_KEY_ID     = R2 access key ID
#   AWS_SECRET_ACCESS_KEY = R2 secret access key
# Locally: export them in your shell. In CI: GitHub secrets (see .github/workflows).
remote_state {
  backend = "s3"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket = local.state_bucket
    key    = "${path_relative_to_include()}/terraform.tfstate"
    region = "auto"

    endpoints = {
      s3 = "https://${local.env.locals.cloudflare_account_id}.r2.cloudflarestorage.com"
    }

    # R2 supports conditional writes, so native S3 lockfiles work (no DynamoDB).
    use_lockfile = true

    # R2 is not AWS: skip AWS-only checks.
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
    use_path_style              = true

    # Terragrunt-only: never create or reconfigure the bucket with AWS-specific APIs
    # (e.g. via `--backend-bootstrap`). Create it once with `wrangler r2 bucket create`.
    disable_bucket_update              = true
    skip_bucket_versioning             = true
    skip_bucket_ssencryption           = true
    skip_bucket_enforced_tls           = true
    skip_bucket_public_access_blocking = true
  }
}
