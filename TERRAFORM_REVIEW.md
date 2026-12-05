# Terraform Anti-pattern Review

## Approval Status
- **Overall status:** APPROVED   <!-- User changes this to APPROVED when they agree -->
- **Allow `terraform plan` in Phase 2:** NO   <!-- User changes this to YES if desired -->
- Review date: 2026-12-04

## 1. Project Overview

**Verified in code:**

- **Tooling:** Terraform modules orchestrated by Terragrunt (`root.hcl` + units under `live/`).
  CI pins Terraform `1.14.0` and Terragrunt `1.2.3` (`.github/workflows/terragrunt.yml:22-23`).
  Locally installed: Terraform `1.17.3`, Terragrunt `1.2.3`.
- **Environments:** one environment, `fabricator` (`live/fabricator/env.hcl`), separated by directory.
  Workspaces are not used.
- **Providers:** `cloudflare/cloudflare ~> 5.0` (locked `5.29.0` in the tunnel unit),
  `hashicorp/random ~> 3.6` (locked `3.9.1`), `bitwarden/bitwarden-secrets ~> 1.0` (locked `1.0.1`).
  Provider blocks are generated from `live/_providers/*.hcl`. Credentials come from environment variables only.
- **Modules (local, no registry or git modules):**
  - `modules/cloudflare/tunnel`: a remotely managed cloudflared tunnel (secret from `random_bytes`),
    its ingress config, proxied CNAME records, and the connector token (output marked sensitive).
  - `modules/cloudflare/access`: a Google identity provider, a reusable allow-by-email policy, and self-hosted Access apps.
  - `modules/bitwarden/secrets-manager`: static and provider-generated secrets in existing Bitwarden projects,
    plus reads of hand-created secrets by key.
- **Dependency flow:** `cloudflare/tunnel` → (token) → `bitwarden/secrets-manager` → (Google OAuth client id/secret) → `cloudflare/access`.
- **Backend:** S3 backend pointed at Cloudflare R2 (bucket `fabricator-terraform-state`), one state key per unit
  (`${path_relative_to_include()}/terraform.tfstate`), locked with native S3 lockfiles (`use_lockfile = true`).
- **CI/CD:** GitHub Actions. A PR runs `run --all plan` and posts the plan as a PR comment. A push to `main` runs
  plan, then `run --all apply` behind the `fabricator` GitHub Environment approval gate.
- `ingress`, `applications` and `generated_secrets` are empty in the live config, so the project looks like a
  freshly built skeleton.

**Assumptions / inference (not verifiable from code):**
- R2 supports the conditional writes that `use_lockfile` needs. The comment at `root.hcl:32` says so; I did not verify it against Cloudflare.
- Which units have already been applied is unknown. See Q-G1.

## 2. Summary
| Severity | Count |
|---|---|
| 🔴 CRITICAL | 0 |
| 🟠 HIGH | 1 |
| 🟡 MEDIUM | 6 |
| 🔵 LOW | 3 |
| ⚪ INFO | 3 |

No hardcoded secrets, committed state files, or committed `.tfvars` were found, either in the working tree or in git history.

## 3. General Questions (user input required)
- **Q-G1:** Which units have already been applied, so that real resources and state exist in R2? (`cloudflare/tunnel`, `bitwarden/secrets-manager`, `cloudflare/access`)
  - **Why this matters:** This decides whether fixes can change resources that already exist and whether a lockfile has to match an existing deployment (TF-002, TF-005, TF-006).
  - **Answer:** This is a new project and there is no resource applied
- **Q-G2:** Is the GitHub repo `fabricator-lab/dume` public or private, and does anyone besides you have write access?
  - **Why this matters:** This changes the severity of TF-001 (secrets exposed to PR plans), TF-003 (action pinning), and TF-009 (personal email in the repo). Plan comments on a public repo also expose hostnames and internal origin URLs.
  - **Answer:** This is a public repo and I'm the only contributor
- **Q-G3:** Is `fabricator` your production environment, meaning real services depend on the tunnel? How much downtime is acceptable if the tunnel or Access gets recreated?
  - **Why this matters:** This sets how strict the lifecycle protections should be (TF-002) and whether the apply-flow change in TF-004 is worth its complexity.
  - **Answer:** Fabricator is a homelab, not a enterprise environment so downtime doesn't matter
- **Q-G4:** May I install `tflint` and `trivy` (via Homebrew) for the Phase 2 checks?
  - **Why this matters:** Without them, Phase 2 checks are limited to `terraform fmt` and `terraform validate`.
  - **Answer:** If needed, but should be done through CI/CD pipeline

## 4. Issues (sorted CRITICAL → INFO)

### TF-001 – Write-capable production credentials are exposed to every PR plan run
- **Severity:** 🟠 HIGH. Anyone who can push a branch, or any code that runs during `plan`, can exfiltrate tokens that control DNS, Zero Trust and all Bitwarden secrets.
- **Category:** Security
- **Confidence:** Medium (the impact depends on Q-G2)
- **Location:** `.github/workflows/terragrunt.yml:31-38` (workflow-level `env`), `.github/workflows/terragrunt.yml:41-77` (`plan` job on `pull_request`)
- **Description:** All five secrets (R2 keys, `CLOUDFLARE_API_TOKEN`, `BW_ACCESS_TOKEN`, `BW_ORGANIZATION_ID`) are set at the workflow level. They are repository secrets, not `fabricator` Environment secrets, so every job and step receives them, including the PR `plan` job. A PR can change module code, and `terraform plan` runs code: data sources such as `external` or `http`, and any provider binary the PR adds. Such a PR can read and send out these tokens before anyone reviews it. The approval gate on the `fabricator` environment protects only the `apply` step. It does not protect the credentials.
  - Verified: the secrets are referenced as `secrets.*` at the workflow level, and the plan job has no environment.
  - Note: GitHub does not pass secrets to `pull_request` runs from forks, so the risk comes from same-repo branches, from collaborators, and from compromised actions (see TF-003).
- **Evidence:**
  ```yaml
  env:
    AWS_ACCESS_KEY_ID: ${{ secrets.R2_ACCESS_KEY_ID }}
    CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
    BW_ACCESS_TOKEN: ${{ secrets.BW_ACCESS_TOKEN }}
  ```
- **Impact:** A leaked Cloudflare token allows DNS hijacking and changes to Access policies. A leaked Bitwarden token exposes every secret the machine account can read, including the Google OAuth secret and the tunnel token. Leaked R2 keys allow reading or overwriting state, which contains secrets (see TF-012).
- **Proposed fix:**
  - **A (recommended):** Move the apply credentials into **`fabricator` Environment secrets**, so they are released only after approval. Give the plan job separate, least-privilege credentials, for example a Cloudflare token with read-only permissions, a Bitwarden machine account with read-only access, and an R2 token for the state bucket only. R2 must still be writable for the lockfile, unless plan runs with `-lock=false`. Declare `env` per job instead of at the workflow level.
    - Pros: a PR can never see the apply credentials.
    - Cons: you must create new tokens and GitHub Environment settings by hand.
  - **B (minimal):** Keep one token set, but move `env` into the jobs and steps that need it and require approval before PR plans run (for example a `fabricator-plan` environment with reviewers).
    - Pros: no new tokens.
    - Cons: a malicious PR still gets full tokens once its plan is approved.
- **Fix risk:** Low for infrastructure: no Terraform resource changes, no state migration. CI breaks until the new secrets and environments exist in GitHub, which is a manual step.
- **Questions (if any):**
  - **Q-001-1:** Option A or B? For A, will you create read-only Cloudflare and Bitwarden credentials?
    - **Answer:** Option A
- **Decision:** [x] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** DONE (code). The new secrets in GitHub are manual; see below.
- **Changes made:**
  - `.github/workflows/terragrunt.yml`: the workflow-level `env` still references the secrets, but they now live only in GitHub Environments. A job sees an environment secret only if the job names that environment, so each job resolves the same names (`R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `CLOUDFLARE_API_TOKEN`, `BW_ACCESS_TOKEN`, `BW_ORGANIZATION_ID`):
    - The `plan` job uses `environment: fabricator-plan`, on pull requests and on pushes to `main`.
    - The `apply` job uses `environment: fabricator-apply`.
  - (2026-12-04, at your request) This replaces the earlier `PLAN_*` repository secrets and the `fabricator` environment.
  - `README.md`: the CI credentials and approval gate text now describes the two environments.
- **Manual actions required:**
  1. **`fabricator-plan` environment secrets** (least privilege):
     - `CLOUDFLARE_API_TOKEN`: the **Read** variants of the permissions in `live/_providers/cloudflare.hcl`. Not verified: whether reading the tunnel token (`cloudflare_zero_trust_tunnel_cloudflared_token`) works with Tunnel **Read**. If the first PR plan fails with 403 there, this token needs Tunnel **Edit**.
     - `BW_ACCESS_TOKEN`: a machine account with **Can read** access to project `fabricator`.
     - `BW_ORGANIZATION_ID`.
     - `R2_ACCESS_KEY_ID` / `R2_SECRET_ACCESS_KEY`: scoped to bucket `fabricator-terraform-state`, Object Read & Write (the lockfile needs write).
     - Deployment branches: leave unrestricted, or allow all branches. PR runs use `refs/pull/*/merge`, so a `main`-only rule would block PR plans. Do not add required reviewers, or every PR plan will wait for approval.
  2. **`fabricator-apply` environment secrets** (write): the same five names, holding the write credentials. Set **Required reviewers** to yourself and **Deployment branches** to `main` only.
  3. **Delete** any repository-level copies of these secrets. Any pull request can edit the workflow and read any repository secret. Also delete the old `fabricator` environment, if you created it.
  4. Rotation: no secret was ever committed, so rotation isn't required. It is recommended if the old write tokens may already have been exposed through PR runs.

### TF-002 – Tunnel and its secret have no `prevent_destroy`
- **Severity:** 🟡 MEDIUM. Recreating the tunnel breaks all ingress, and the outage lasts until the connector is restarted by hand. Likelihood is reduced because CI requires approval before apply.
- **Category:** Reliability
- **Confidence:** Medium
- **Location:** `modules/cloudflare/tunnel/main.tf:1-10`
- **Description:** `cloudflare_zero_trust_tunnel_cloudflared.this` and `random_bytes.tunnel_secret` have no `lifecycle { prevent_destroy = true }`. Several things replace the tunnel: removing the unit, an accidental change that forces replacement, or a replaced `random_bytes`. A replacement gives the tunnel a new ID, updates every CNAME, and invalidates the connector token that cloudflared on fabricator uses. Inference: in Cloudflare provider v5, changing `tunnel_secret` / `config_src` forces replacement. I have not verified this against the provider source.
- **Evidence:**
  ```hcl
  resource "random_bytes" "tunnel_secret" { length = 32 }
  resource "cloudflare_zero_trust_tunnel_cloudflared" "this" { ... tunnel_secret = random_bytes.tunnel_secret.base64 }
  ```
- **Impact:** Every hostname routed through the tunnel is down until the new token is in Bitwarden and cloudflared is restarted with it.
- **Proposed fix:** Add `lifecycle { prevent_destroy = true }` to both resources. Optionally, protect `cloudflare_zero_trust_access_identity_provider.google` too (`modules/cloudflare/access/main.tf:3`).
- **Fix risk:** Low. No address change, no recreation, no state migration. A deliberate future destroy will need a code change first.
- **Questions (if any):**
  - **Q-002-1:** Should the Access identity provider get `prevent_destroy` as well?
    - **Answer:** Don't have to
- **Decision:** [x] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** Approved in chat on 2026-12-04: tunnel + random_bytes only, not the Access identity provider.
- **Fix status:** DONE
- **Changes made:** `modules/cloudflare/tunnel/main.tf`: added `lifecycle { prevent_destroy = true }` to `random_bytes.tunnel_secret` and `cloudflare_zero_trust_tunnel_cloudflared.this`. No address change. The Access identity provider is unchanged, as you answered.
- **Manual actions required:** To destroy the tunnel on purpose later, first remove both `lifecycle` blocks.

### TF-003 – GitHub Actions are pinned to mutable tags, not commit SHAs
- **Severity:** 🟡 MEDIUM. A supply-chain risk on a pipeline that holds production credentials (see TF-001).
- **Category:** Security
- **Confidence:** High
- **Location:** `.github/workflows/terragrunt.yml:47, 49, 58, 66, 87, 89, 95`
- **Description:** `actions/checkout@v5`, `hashicorp/setup-terraform@v3` and `gruntwork-io/terragrunt-action@v3` are tag references. If the upstream action is compromised, its owners can move those tags. The code then runs with all the secrets from TF-001.
- **Evidence:** `uses: gruntwork-io/terragrunt-action@v3`
- **Impact:** A compromised action could steal credentials or tamper with apply.
- **Proposed fix:** Pin each action to a full commit SHA with a version comment (`uses: owner/action@<sha> # v3.x.y`). Optionally, add Dependabot for `github-actions` so the SHAs stay current.
- **Fix risk:** Low. CI only. Looking up the current SHAs needs network access, which I would do via `git ls-remote` in Phase 2.
- **Questions (if any):**
  - **Q-003-1:** Also add `.github/dependabot.yml` for action updates?
    - **Answer:** Yes
- **Decision:** [x] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** DONE
- **Changes made:**
  - `.github/workflows/terragrunt.yml`: pinned each action to a commit SHA within its current major version, so behavior is unchanged: `actions/checkout` → v5.1.0 (`fbc6f39…`), `hashicorp/setup-terraform` → v3.1.2 (`b9cd54a…`), `gruntwork-io/terragrunt-action` → v3.4.1 (`8c1d96b…`). The SHAs were resolved with `git ls-remote` on 2026-12-04.
  - New `.github/dependabot.yml`: weekly `github-actions` updates.
- **Manual actions required:** None. Newer major versions exist (checkout v7, setup-terraform v4); Dependabot will propose them as PRs.

### TF-004 – CI applies a fresh plan, not the plan that was reviewed
- **Severity:** 🟡 MEDIUM. What gets approved can differ from what gets applied.
- **Category:** Reliability
- **Confidence:** High
- **Location:** `.github/workflows/terragrunt.yml:79-102`
- **Description:** The `apply` job runs `run --all apply`, which plans again and auto-approves. Between the reviewed plan (in the PR comment or the push-plan log) and the apply, things can change: state can drift, Bitwarden data can change (`read_secrets` and `list_secrets` are read live), or another commit can land. The environment approval does not bind to a specific plan.
- **Evidence:** `tg_command: run --all apply` with no plan file input.
- **Impact:** Changes nobody reviewed, including destroys or replacements, could be applied after approval.
- **Proposed fix:**
  - **A:** Save plan files (`run --all plan -out=tfplan`), upload them as artifacts, and apply those files after approval.
    - Pros: what was reviewed is exactly what gets applied.
    - Cons: harder with Terragrunt dependencies. The first rollout of a dependent unit is planned against mock outputs, so its saved plan is stale. It also needs artifact handling of `.terragrunt-cache`.
  - **B (recommended for this project size):** Keep re-planning, but make apply fail on unexpected destroys. For example, run a plan step in the apply job that rejects any `delete` actions unless a label or input allows them. Combined with TF-002, this covers the dangerous case.
  - **C:** Accept the risk and document it in the README.
- **Fix risk:** Low for infrastructure. CI only; no resource changes.
- **Questions (if any):**
  - **Q-004-1:** A, B, or C?
    - **Answer:** B
- **Decision:** [x] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** Clarified in chat on 2026-12-04: no override. CI always refuses deletes/replacements; destroys are run locally.
- **Fix status:** DONE
- **Changes made:** `.github/workflows/terragrunt.yml` `apply` job: two steps added before `Apply`.
  1. `run --all --json-out-dir $RUNNER_TEMP/tfplans -- plan`
  2. A `jq` check that fails the job if any `resource_changes[].change.actions` contains `delete`, which covers both destroy and replace. There is no override, as you chose: run destroys locally.
  - Verified locally: the `jq` filter, using synthetic plan JSON; Terragrunt 1.2.3's flag parsing, in an empty directory; and YAML syntax.
  - Not verified: an actual CI run.
- **Manual actions required:** None. Watch the first `main` run to confirm the JSON plans land in `$RUNNER_TEMP/tfplans`.
- **Remaining risk:** `Apply` still plans again a few seconds after the check, so a change in that window would not be caught. This is accepted under option B.

### TF-005 – Terraform version differs between local and CI; versions are not enforced
- **Severity:** 🟡 MEDIUM. A reproducibility risk: state written by one version gets read by another.
- **Category:** Versioning
- **Confidence:** High for the mismatch. Medium for its consequences.
- **Location:** `.github/workflows/terragrunt.yml:22-23`; `modules/*/*/versions.tf:2` (`required_version = ">= 1.10"`); `root.hcl` (no `terraform_version_constraint` / `terragrunt_version_constraint`)
- **Description:** CI uses Terraform `1.14.0`, and the local machine has `1.17.3`. `required_version` has no upper bound, and Terragrunt version constraints are not set at all. Running locally and in CI against the same state means two Terraform versions operate on it. Assumption: Terraform 1.x promises cross-version state compatibility, but behavior, planning, and provider protocol details still differ, and newer-only language features would break CI.
- **Evidence:** `TF_VERSION: "1.14.0"` vs local `Terraform v1.17.3`.
- **Impact:** A plan that passes locally can fail or differ in CI, and the reverse.
- **Proposed fix:** Choose one version. Set it in CI, in a version file (`.terraform-version` / `.tool-versions` / `mise.toml`), and in `root.hcl` as `terraform_version_constraint` and `terragrunt_version_constraint`. Optionally, tighten `required_version`, for example `~> 1.14`.
- **Fix risk:** Low. No resource changes. Developers on another version will be blocked until they switch, which is the intended effect.
- **Questions (if any):**
  - **Q-005-1:** Which Terraform version should be standard: `1.14.x` (CI) or `1.17.x` (local)? Which version manager do you use, if any (tfenv, mise, asdf)?
    - **Answer:** 1.17.x
- **Decision:** [x] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** Clarified in chat on 2026-12-04: pin local version with `.terraform-version`.
- **Fix status:** DONE
- **Changes made:**
  - `.github/workflows/terragrunt.yml`: `TF_VERSION` changed from `1.14.0` to `1.17.3`.
  - New `.terraform-version` containing `1.17.3`.
  - `root.hcl`: added `terraform_version_constraint = "~> 1.17.0"` and `terragrunt_version_constraint = "~> 1.2.3"`.
  - Module `required_version` was left at `>= 1.10`: the modules stay reusable, and `root.hcl` enforces the version for this repo.
- **Manual actions required:** None. Your local Terraform 1.17.3 already matches.

### TF-006 – `cloudflare/access` unit has no committed `.terraform.lock.hcl`
- **Severity:** 🟡 MEDIUM. The Cloudflare provider floats across all 5.x releases for this unit.
- **Category:** Versioning
- **Confidence:** High
- **Location:** `live/fabricator/cloudflare/access/` (no lockfile); constraint at `modules/cloudflare/access/versions.tf:7` (`~> 5.0`)
- **Description:** The `tunnel` and `bitwarden` units commit lockfiles. `access` does not, so every CI run resolves the newest Cloudflare 5.x. Today that resolves to `5.29.0`, the same as the tunnel unit. Cloudflare's v5 provider has historically changed schemas between minor releases (inference).
- **Evidence:** `git ls-files` lists lockfiles only for `bitwarden/secrets-manager` and `cloudflare/tunnel`.
- **Impact:** A new provider release could change plans or break `cloudflare/access` without any code change.
- **Proposed fix:** Create the lockfile with `terraform providers lock -platform=linux_amd64 -platform=<your local platform>` in a copy of the module, which needs no backend or credentials. Then commit it as `live/fabricator/cloudflare/access/.terraform.lock.hcl`, pinned to `5.29.0` to match the tunnel unit. Optionally, regenerate the other two lockfiles with the same platform list.
- **Fix risk:** Low. No resource changes.
- **Questions (if any):**
  - **Q-006-1:** Which local platform(s) should be locked (for example `darwin_arm64`)? Should the other two lockfiles also be refreshed for multiple platforms?
    - **Answer:** darwin_arm64
- **Decision:** [x] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** DONE
- **Changes made:** New `live/fabricator/cloudflare/access/.terraform.lock.hcl`, with `cloudflare/cloudflare` pinned to `5.29.0` (seeded from the tunnel unit's lock) and h1 hashes for `linux_amd64` and `darwin_arm64`. It was generated with `terraform providers lock` in a scratch copy, so no backend was involved. The other two lockfiles are unchanged.
- **Manual actions required:** None.

### TF-007 – State bucket has no versioning or backup
- **Severity:** 🟡 MEDIUM. A corrupted or overwritten state file cannot be restored.
- **Category:** State
- **Confidence:** Medium
- **Location:** `root.hcl:45-49` (`skip_bucket_versioning = true`, `disable_bucket_update = true`)
- **Description:** Nothing in the repo provides state history: no bucket versioning and no backup step. Assumption: R2 does not offer S3-style object versioning, which is why the flags skip it. Please confirm.
- **Evidence:** `skip_bucket_versioning = true`
- **Impact:** A bad `state push`, a bug, or deleted objects would lose the mapping to real resources. Recovery would mean importing every resource by hand.
- **Proposed fix:**
  - **A:** In the CI apply job, copy each unit's state object to a dated backup prefix or a second bucket before `apply`.
  - **B:** A scheduled job that syncs the state bucket to backup storage.
  - **C:** Use an R2 feature for this, if your account has one (to confirm).
- **Fix risk:** Low. No Terraform resource changes. Note that backups contain secrets (see TF-012), so they need the same access control.
- **Questions (if any):**
  - **Q-007-1:** Which option? Where should backups live?
    - **Answer:** Don't have to care about this
- **Decision:** [ ] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** NOT_STARTED (not approved; no action taken, per your instruction)

### TF-008 – README contradicts the code (state bucket name, token permissions)
- **Severity:** 🔵 LOW. Documentation only, but following it would create the wrong bucket.
- **Category:** Code Quality
- **Confidence:** High
- **Location:** `README.md:28, 32` vs `root.hcl:8`; `README.md:40` vs `live/_providers/cloudflare.hcl:3-4` and `README.md:74-75`
- **Description:** The README names the bucket `dume-tfstate` and says to create it, but `root.hcl` uses `fabricator-terraform-state`. The credentials block lists only Tunnel and DNS permissions for `CLOUDFLARE_API_TOKEN`; the Access permissions appear only further down.
- **Evidence:** `README.md:32: wrangler r2 bucket create dume-tfstate` vs `root.hcl:8: state_bucket = "fabricator-terraform-state"`
- **Impact:** Someone bootstrapping from the README gets a wrong bucket name or an under-scoped token.
- **Proposed fix:** Change the README to use `fabricator-terraform-state` and list the full token scope in one place.
- **Fix risk:** None.
- **Questions (if any):** none
- **Decision:** [ ] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** NOT_STARTED (not approved; no action taken, per your instruction)

### TF-009 – Personal email address committed in live config
- **Severity:** 🔵 LOW. PII exposure, relevant only if the repo is or becomes public. It is not a credential.
- **Category:** Security
- **Confidence:** Medium (depends on Q-G2)
- **Location:** `live/fabricator/cloudflare/access/terragrunt.hcl:38-40`
- **Description:** The allow-list contains a personal Gmail address in plain text.
- **Evidence:** `allowed_emails = ["d***@gmail.com"]`
- **Impact:** The address is exposed to anyone who can read the repo. It also tells an attacker which account to phish to get past Access.
- **Proposed fix:**
  - **A:** Read the list from a Bitwarden secret through `read_secrets`, the same way as the OAuth client.
  - **B:** Read it from an env var (`get_env("ACCESS_ALLOWED_EMAILS")`) set locally and as a CI secret.
  - **C:** Accept as is, if the repo is private.
- **Fix risk:** Low. The policy updates in place if the value is unchanged. The existing precondition (`modules/cloudflare/access/main.tf:24-27`) fails the plan if the list ends up empty, so a missing variable cannot lock you out.
- **Questions (if any):**
  - **Q-009-1:** A, B, or C?
    - **Answer:** _<user fills in>_
- **Decision:** [ ] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** NOT_STARTED (not approved; no action taken, per your instruction)

### TF-010 – Module variables lack `validation` blocks
- **Severity:** 🔵 LOW. Bad input fails late, at the API, instead of at plan time.
- **Category:** Code Quality
- **Confidence:** High
- **Location:** `modules/cloudflare/tunnel/variables.tf:1-23`, `modules/cloudflare/access/variables.tf:1-47`, `modules/bitwarden/secrets-manager/variables.tf:21-31`
- **Description:** All variables have `type` and `description`, but none have `validation`. Useful checks: `account_id` / `zone_id` are 32 hex characters; `ingress[*].service` matches `^(https?|tcp|ssh|rdp|unix|http_status):`; `session_duration` matches `^[0-9]+(h|m|s)$`-style values; `generated_secrets[*].length` is within a sane range; `allowed_emails` looks like an email.
- **Evidence:** `variable "account_id" { description = "Cloudflare account ID." type = string }`
- **Impact:** Typos surface as provider or API errors during apply.
- **Proposed fix:** Add `validation` blocks for the checks above.
- **Fix risk:** Low. No resource changes. All current inputs would pass these checks.
- **Questions (if any):** none
- **Decision:** [ ] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** NOT_STARTED (not approved; no action taken, per your instruction)

### TF-011 – CI has no `validate`, lint or security scan step
- **Severity:** ⚪ INFO
- **Category:** Code Quality
- **Confidence:** High
- **Location:** `.github/workflows/terragrunt.yml:54-63`
- **Description:** CI checks formatting only, then plans. Running `terraform validate` on each module (with `init -backend=false`), `tflint`, and `trivy config` would catch errors before plan and without credentials.
- **Proposed fix:** Add a credential-free `lint` job that runs before `plan`, with no secrets in its environment.
- **Fix risk:** None for infrastructure.
- **Questions (if any):**
  - **Q-011-1:** Which tools do you want in CI (validate only / + tflint / + trivy)?
    - **Answer:** _<user fills in>_
- **Decision:** [ ] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** NOT_STARTED (not approved; no action taken, per your instruction)

### TF-012 – State files hold high-value secrets in plaintext
- **Severity:** ⚪ INFO. Inherent to how these providers work today. This item asks for awareness and access control.
- **Category:** Security
- **Confidence:** High
- **Location:** `modules/cloudflare/tunnel/main.tf:1-3, 45-48`; `modules/bitwarden/secrets-manager/secrets.tf:1-20`, `reads.tf:16-20`; `modules/cloudflare/access/main.tf:8-11`
- **Description:** The tunnel secret, the connector token (in both the tunnel and Bitwarden state), the Google OAuth client secret (in both the Bitwarden and Access state), and every managed or generated Bitwarden secret are stored in R2 state. `sensitive = true` hides values in output only, not in state. The R2 access key therefore works as a master key to all of these. A local `.env` (gitignored, never committed, verified) also holds every production credential in plaintext.
- **Proposed fix:** No code change for now. Recommendations:
  - Scope the R2 token to this bucket only.
  - Use separate R2 tokens for local use and CI.
  - Move from `.env` to loading credentials on demand, for example `bws run` or `op run`.
  - Adopt ephemeral resources or write-only arguments (Terraform ≥ 1.11) once these providers support them.
- **Fix risk:** N/A
- **Questions (if any):** none
- **Decision:** [ ] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** NOT_STARTED (not approved; no action taken, per your instruction)

### TF-013 – State keys come from directory paths, so moving a unit orphans its state
- **Severity:** ⚪ INFO
- **Category:** State
- **Confidence:** High
- **Location:** `root.hcl:25`
- **Description:** `key = "${path_relative_to_include()}/terraform.tfstate"` is a common and reasonable pattern. Its side effect: renaming or moving a unit directory points it at a new, empty state. The next plan would then try to create every resource again, which collides with or duplicates the real ones. Nothing in the repo warns about this.
- **Proposed fix:** Add a README note: before moving a unit, copy its state object to the new key, or pin `key` explicitly for that unit.
- **Fix risk:** None (documentation).
- **Questions (if any):** none
- **Decision:** [ ] APPROVE   [ ] REJECT   [ ] DEFER   <!-- user marks with [x] -->
- **Reviewer notes:** _<optional>_
- **Fix status:** NOT_STARTED (not approved; no action taken, per your instruction)

## 5. What Is Done Well
These parts don't need changes:

- **Secrets handling:** no secrets in code or git history; `.env`, `*.tfvars`, `*.tfstate*`, `.terraform/` and `.terragrunt-cache/` are gitignored. Sensitive inputs and outputs are marked `sensitive` (`secrets`, `google_client_*`, `token`, `read_secret_values`). Project names are carefully unwrapped with `nonsensitive()` only where safe.
- **State:** remote, one state per unit (small blast radius), native locking, `-lock-timeout` set in CI.
- **Code quality:** `for_each` keyed on stable map keys everywhere, so no `count`-on-list problems. No provisioners, `null_resource`, `depends_on` or `ignore_changes`.
- **Fail-fast checks:** preconditions and postconditions with clear messages (Bitwarden project and secret existence, non-empty `allowed_emails`).
- **Formatting and validation:** `terraform fmt -check` and `terragrunt hcl fmt --check` pass; all three modules pass `terraform validate`.
- **CI:** PR plans are cancelled when a new commit arrives, main runs never cancel each other, apply is gated by an environment approval, and token permissions are minimal (`contents: read`).
- **Structure:** clean separation into provider-agnostic modules, generated provider blocks, and per-env `env.hcl`. Dependencies between units use mocks limited to `init`/`validate`/`plan`.

## 6. Scope & Limitations of This Review
- **No `terraform plan` and no state access:** I could not confirm what is deployed, whether there is drift, or whether resources would be replaced (see Q-G1).
- **`tflint`, `tfsec`/`trivy` and `checkov` are not installed:** only `terraform fmt`, `terragrunt hcl fmt` and `terraform validate` were run. `validate` ran on copies of the modules in a scratch directory, using `init -backend=false`, so the workspace stayed untouched.
- **Terragrunt unit-level validation was not run:** it needs backend credentials and dependency outputs.
- **GitHub and Cloudflare settings were not checked:** `gh` is not installed, so repo visibility, branch protection, `fabricator` environment reviewers, and R2 bucket settings (public access, versioning) could not be checked.
- **Provider behavior claims are marked as inference:** these include which attribute changes force a tunnel replacement, R2 conditional-write and versioning support, and Terraform cross-version state compatibility. I did not verify them against upstream documentation.

## 7. Phase 2 Results

**Issues:** 6 fixed (TF-001 to TF-006), 0 blocked. 7 were not approved and left untouched (TF-007 to TF-013).

**Files changed:**
- `.github/workflows/terragrunt.yml`
- `.github/dependabot.yml` (new)
- `.terraform-version` (new)
- `root.hcl`
- `modules/cloudflare/tunnel/main.tf`
- `live/fabricator/cloudflare/access/.terraform.lock.hcl` (new)
- `README.md` (only the CI secrets paragraph)

**Checks:**
| Check | Result |
|---|---|
| `terraform fmt -check -recursive modules` | ✅ pass |
| `terragrunt hcl fmt --check` | ✅ pass |
| `terraform validate` (all 3 modules, `init -backend=false`, scratch copies) | ✅ pass |
| `terragrunt hcl validate` (tunnel unit, after the `root.hcl` change) | ✅ pass |
| Workflow + Dependabot YAML parse | ✅ pass |
| `tflint` / `trivy` | ⏭ not run: not installed, and you asked for these to run in CI (TF-011 not approved) |
| `terraform plan` | ⏭ not run: not allowed (`NO`). Nothing is deployed yet (Q-G1), so no resource can be destroyed or replaced by these changes |

**Resource address changes:** none, so no `moved` blocks were needed.

**Remaining risks:**
- CI will fail until the TF-001 manual steps are done, because the `fabricator-plan` and `fabricator-apply` secrets don't exist yet.
- Still unverified (TF-001): whether a read-only Cloudflare token can read the tunnel token during plan.
- Still unverified (TF-004): the delete check has not run in real CI yet.
- Because the repo is public, PR plan comments show hostnames and origin URLs once `ingress` and `applications` are filled in.
- Not approved: TF-007 (no state backup) and TF-009 (email in a public repo).

**Before the first `apply`:**
1. Complete the TF-001 manual actions: secrets in both `fabricator-plan` and `fabricator-apply`, the `main`-only deployment rule on `fabricator-apply`, and deleting the repository-level secrets.
2. Open a PR with these changes and confirm the PR plan succeeds with the `fabricator-plan` credentials.
3. Merge, check that the delete-check step passes on `main`, then approve the `fabricator-apply` environment.
