# dume

Terraform-managed workloads for Fabricator, orchestrated with Terragrunt.

## Layout

```
root.hcl                        # shared Terragrunt config: state backend
modules/                        # plain Terraform modules, one folder per provider, one module per service
  cloudflare/
    tunnel/                     # tunnel + ingress config + proxied DNS records
    access/                     # Google identity provider, allow policy, Access applications
  bitwarden/
    secrets-manager/            # secrets across one or more existing projects
live/
  _providers/                   # provider blocks, generated into units that include them
  fabricator/
    env.hcl                     # non-secret env settings (account/zone IDs, ...)
    cloudflare/
      tunnel/                   # unit
      access/                   # unit, Google sign-in for Cloudflare Access (reads OAuth client from bitwarden)
    bitwarden/
      secrets-manager/          # unit, depends on cloudflare/tunnel (stores its token)
```

## State

Terraform state is stored in the Cloudflare R2 bucket `dume-tfstate` (set in `root.hcl`),
one key per unit, using S3 native lockfiles. Create the bucket once:

```sh
wrangler r2 bucket create dume-tfstate
```

## Credentials

```sh
export AWS_ACCESS_KEY_ID=...      # R2 API token access key ID (Object Read & Write on the state bucket)
export AWS_SECRET_ACCESS_KEY=...  # R2 API token secret access key
export CLOUDFLARE_API_TOKEN=...   # Account > Cloudflare Tunnel: Edit, Zone > DNS: Edit
export BW_ACCESS_TOKEN=...        # Bitwarden Secrets Manager machine account token
export BW_ORGANIZATION_ID=...
```

The Bitwarden provider cannot create projects. Secrets go to `bitwarden_default_project`
in `live/fabricator/env.hcl` (currently `fabricator`) unless they set `project`. Create every
project you reference in the Bitwarden UI and give the machine account **Read & Write**
access to each.

In CI, credentials are GitHub **environment secrets**, with the same names in both
environments: `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `CLOUDFLARE_API_TOKEN`,
`BW_ACCESS_TOKEN`, `BW_ORGANIZATION_ID`.

- `fabricator-plan` (`plan` job, pull requests and pushes to `main`): least privilege. That means
  an R2 token for the state bucket only, a Cloudflare token with the permissions below as Read
  instead of Edit, and a Bitwarden machine account with read-only access.
- `fabricator-apply` (`apply` job, after merge): write credentials. Set required reviewers,
  and limit deployment branches to `main`.

Do not store these as repository secrets: a pull request can edit the workflow and read any
repository secret.

## Google sign-in for Cloudflare Access

Google has no API for creating OAuth clients, so this part is manual (once):

1. In [Google Cloud Console](https://console.cloud.google.com/), create or pick a project.
2. **Google Auth Platform → Branding / Audience**: set up the consent screen as
   **External**, then publish it (only `openid`, `email` and `profile` are used, so no
   Google verification is needed). Left in *Testing*, only listed test users can sign in.
3. **Clients → Create client → Web application**:
   - Authorized JavaScript origin: `https://<team-name>.cloudflareaccess.com`
   - Authorized redirect URI: `https://<team-name>.cloudflareaccess.com/cdn-cgi/access/callback`

   `<team-name>` is in Cloudflare Zero Trust → Settings → Team name and domain.
4. Save the client ID and secret in Bitwarden Secrets Manager (project `fabricator`) as
   `google-oauth-client-id` and `google-oauth-client-secret`.

The `bitwarden/secrets-manager` unit reads them (`read_secrets`) and `cloudflare/access`
uses them. Set `allowed_emails` and `applications` in
`live/fabricator/cloudflare/access/terragrunt.hcl`.

The Cloudflare API token also needs **Account → Access: Apps and Policies → Edit** and
**Account → Access: Organizations, Identity Providers, and Groups → Edit**.

## CI/CD

`.github/workflows/terragrunt.yml`, built on `gruntwork-io/terragrunt-action` and `hashicorp/setup-terraform`:

1. Pull request to `main` → `plan`, posted as a PR comment.
2. Merge to `main` → `plan` again → `apply` waits for manual approval → `apply`.

The approval gate is the `fabricator-apply` GitHub Environment. Create it once under
Settings → Environments → `fabricator-apply` and add yourself as a required reviewer.

## Usage

```sh
cd live/fabricator
terragrunt run --all plan
terragrunt run --all apply

# single unit
cd live/fabricator/cloudflare/tunnel && terragrunt apply
```

Then run the connector on fabricator with the token stored in Bitwarden:

```sh
cloudflared tunnel run --token "$(bws secret get <secret-id> | jq -r .value)"
```
