include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "provider" {
  path = "${get_repo_root()}/live/_providers/bitwarden.hcl"
}

terraform {
  source = "${get_repo_root()}/modules/bitwarden/secrets-manager"

  # Bitwarden rate-limits the API (429 "Slow down!"). Terraform's default of 10
  # concurrent operations trips it with this many secrets, so go one at a time.
  extra_arguments "bitwarden_rate_limit" {
    commands  = ["plan", "apply", "destroy", "refresh"]
    arguments = ["-parallelism=1"]
  }
}

# If a 429 still gets through, re-run: secrets already created are in state.
errors {
  retry "bitwarden_rate_limit" {
    retryable_errors   = ["(?s).*429 Too Many Requests.*", "(?s).*Slow down!.*"]
    max_attempts       = 5
    sleep_interval_sec = 10
  }
}

dependency "tunnel" {
  config_path = "../../cloudflare/tunnel"

  mock_outputs = {
    id    = "00000000-0000-0000-0000-000000000000"
    token = "mock-token"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
  # The tunnel's state can exist without every output (e.g. `token` added after its
  # last apply). Fill missing outputs from the mocks during plan instead of failing.
  mock_outputs_merge_strategy_with_state = "shallow"
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

inputs = {
  # Secrets go here unless they set `project`.
  default_project = local.env.bitwarden_default_project

  # Pause after each secret is created, to stay under Bitwarden's rate limit.
  create_delay_seconds = 3

  # Consumed by cloudflared on fabricator: `cloudflared tunnel run --token <value>`.
  secrets = {
    "cloudflare-tunnel-token-${local.env.environment}" = {
      value = dependency.tunnel.outputs.token
      note  = "Managed by Terragrunt (dume). cloudflared connector token."
    }
  }

  generated_secrets = {
    "/ai/jarvis/jarvis-keys-secret/API_KEY"                                              = { length = 48, note = "Jarvis API key used by clients to authenticate to the Jarvis service." }
    "/ai/litellm/litellm-credentials-secret/GEMINI_API_KEY"                              = { length = 48, note = "Google Gemini API key used by LiteLLM as an upstream provider." }
    "/ai/litellm/litellm-masterkey-secret/DEEPSEEK_API_KEY"                              = { length = 48, note = "DeepSeek API key used by LiteLLM as an upstream provider." }
    "/ai/litellm/litellm-masterkey-secret/MASTER_KEY"                                    = { length = 48, note = "LiteLLM proxy master key (admin key for the proxy and virtual-key management)." }
    "/ai/litellm/litellm-masterkey-secret/OPENROUTER_API_KEY"                            = { length = 48, note = "OpenRouter API key used by LiteLLM as an upstream provider." }
    "/ai/litellm/litellm-postgresql-secret/endpoint"                                     = { length = 48, note = "PostgreSQL endpoint (host:port) for the LiteLLM database." }
    "/ai/litellm/litellm-postgresql-secret/password"                                     = { length = 48, note = "PostgreSQL password for the LiteLLM database user." }
    "/ai/litellm/litellm-postgresql-secret/username"                                     = { length = 48, note = "PostgreSQL username for the LiteLLM database." }
    "/ai/openclaw/openclaw-secret/ANTHROPIC_API_KEY"                                     = { length = 48, note = "Anthropic API key used by OpenClaw." }
    "/ai/openclaw/openclaw-secret/OPENCLAW_GATEWAY_TOKEN"                                = { length = 48, note = "OpenClaw gateway auth token for clients connecting to the gateway." }
    "/cicd/argo-workflows/argo-workflows-auth-secret/database-password"                  = { length = 48, note = "Argo Workflows database password (workflow archive / persistence)." }
    "/computation/airflow/airflow-auth-secret/airflow-fernet-key"                        = { length = 48, note = "Airflow Fernet key used to encrypt connections and variables in the metadata DB." }
    "/computation/airflow/airflow-auth-secret/airflow-password"                          = { length = 48, note = "Airflow web UI admin user password." }
    "/computation/airflow/airflow-auth-secret/airflow-secret-key"                        = { length = 48, note = "Airflow webserver secret key (Flask session signing)." }
    "/computation/airflow/airflow-pg-secret/airflow-pg-password"                         = { length = 48, note = "PostgreSQL password for the Airflow metadata database." }
    "/computation/airflow/airflow-redis-secret/redis-password"                           = { length = 48, note = "Redis password for the Airflow Celery broker." }
    "/computation/jupyterhub/jupyterhub-pg-secret/jupyterhub-pg-password"                = { length = 48, note = "PostgreSQL password for the JupyterHub database." }
    "/computation/nifi/nifi-tls-keystore-secret/password"                                = { length = 48, note = "Password for the NiFi TLS keystore/truststore." }
    "/computation/unitycatalog/unitycatalog-pg-secret"                                   = { length = 48, note = "PostgreSQL password for the Unity Catalog database." }
    "/databases/elasticsearch/kibana-auth-secret/kibana-password"                        = { length = 48, note = "Kibana system user password for connecting to Elasticsearch." }
    "/databases/mysql/mysql-auth-secret/mysql-password"                                  = { length = 48, note = "MySQL application user password." }
    "/databases/mysql/mysql-auth-secret/mysql-replication-password"                      = { length = 48, note = "MySQL replication user password." }
    "/databases/mysql/mysql-auth-secret/mysql-root-password"                             = { length = 48, note = "MySQL root user password." }
    "/databases/opensearch/opensearch-admin-secret/init-password"                        = { length = 48, note = "OpenSearch initial admin password." }
    "/databases/postgresql/pgbouncer-auth-secret/authPassword"                           = { length = 48, note = "PgBouncer auth_user password (used for auth_query lookups)." }
    "/databases/postgresql/pgbouncer-auth-secret/authUsername"                           = { length = 48, note = "PgBouncer auth_user username." }
    "/databases/postgresql/postgresql-auth-secret/password"                              = { length = 48, note = "PostgreSQL custom application user password." }
    "/databases/postgresql/postgresql-auth-secret/postgres-password"                     = { length = 48, note = "PostgreSQL superuser (postgres) password." }
    "/databases/postgresql/postgresql-auth-secret/replication-password"                  = { length = 48, note = "PostgreSQL replication user password." }
    "/databases/postgresql/postgresql-initdb-credential/POSTGRESQL_INITSCRIPTS_PASSWORD" = { length = 48, note = "Password used by PostgreSQL initdb scripts to connect." }
    "/databases/postgresql/postgresql-initdb-credential/POSTGRESQL_INITSCRIPTS_USERNAME" = { length = 48, note = "Username used by PostgreSQL initdb scripts to connect." }
    "/databases/postgresql/postgresql-initdb-secret/init.sql"                            = { length = 48, note = "SQL init script run on first PostgreSQL start (creates databases/users)." }
    "/databases/redis/redis-password-secret/redis-password"                              = { length = 48, note = "Redis auth password." }
    "/monitoring/grafana/grafana-oncall-cipher-secret/mirageSecretKey"                   = { length = 48, note = "Grafana OnCall Mirage secret key (encrypts sensitive DB fields)." }
    "/monitoring/grafana/grafana-oncall-cipher-secret/secretKey"                         = { length = 48, note = "Grafana OnCall Django secret key." }
    "/monitoring/observability/grafana-auth-secret/admin-password"                       = { length = 48, note = "Grafana admin password." }
    "/monitoring/observability/grafana-auth-secret/admin-user"                           = { length = 48, note = "Grafana admin username." }
    "/operators/cnpg/cnpg-superuser-secret/password"                                     = { length = 48, note = "CloudNativePG cluster superuser password." }
    "/operators/cnpg/cnpg-superuser-secret/username"                                     = { length = 48, note = "CloudNativePG cluster superuser username." }
    "/others/arc/arc-github-secret/github-token"                                         = { length = 48, note = "GitHub token used by Actions Runner Controller to register self-hosted runners." }
    "/others/code-server/code-server-secret/code-server-password"                        = { length = 48, note = "code-server web IDE login password." }
    "/others/code-server/code-server-ssh/code-server-sshkey"                             = { length = 48, note = "SSH private key mounted into code-server (e.g. for Git access)." }
    "/others/code-server/code-server-ssh/code-server-sshkey-pub"                         = { length = 48, note = "SSH public key matching code-server-sshkey." }
    "/security/keycloak/keycloak-auth-secret/keycloak-password"                          = { length = 48, note = "Keycloak admin user password." }
    "/security/keycloak/keycloak-pg-secret/keycloak-pg-password"                         = { length = 48, note = "PostgreSQL password for the Keycloak database." }
    "/storage/minio/minio-auth-secret/root-password"                                     = { length = 48, note = "MinIO root user password." }
    "/storage/minio/minio-auth-secret/root-user"                                         = { length = 48, note = "MinIO root username." }
    "/warehouse/keycloak/clickhouse-auth-secret/clickhouse-password"                     = { length = 48, note = "ClickHouse default user password." }
    "core/argo-cd/argocd-git-repo-secret/password"                                       = { length = 48, note = "Password/token Argo CD uses to access the Git repository." }
    "core/argo-cd/argocd-git-repo-secret/username"                                       = { length = 48, note = "Username Argo CD uses to access the Git repository." }
    "core/cloudflared/cloudflare-secret/account-id"                                      = { length = 48, note = "Cloudflare account ID for the cloudflared tunnel." }
    "core/cloudflared/cloudflare-secret/tunnel-id"                                       = { length = 48, note = "Cloudflare tunnel ID used by cloudflared." }
    "core/cloudflared/cloudflare-secret/tunnel-secret"                                   = { length = 48, note = "Cloudflare tunnel secret used by cloudflared credentials." }
    "others/headlamp/oidc-secret/client-id"                                              = { length = 48, note = "OIDC client ID for Headlamp login." }
    "others/headlamp/oidc-secret/client-secret"                                          = { length = 48, note = "OIDC client secret for Headlamp login." }
    "others/headlamp/oidc-secret/issuer-url"                                             = { length = 48, note = "OIDC issuer URL for Headlamp login." }
    "others/headlamp/oidc-secret/scopes"                                                 = { length = 48, note = "OIDC scopes requested by Headlamp." }
    "storage/seaweedfs/seaweedfs-s3"                                                     = { length = 48, note = "SeaweedFS S3 gateway credentials." }
    "regcred"                                                                            = { length = 48, note = "Container registry pull credentials (imagePullSecret)." }
  }

  # Existing secrets created by hand, exposed to other units as `read_secret_values`.
  read_secrets = [
    # Google OAuth client used as the Cloudflare Access identity provider (cloudflare/access).
    "google-oauth-client-id",
    "google-oauth-client-secret",
  ]
}
