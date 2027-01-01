# Kafka Cluster Manager (KCM) 🧠📊

Kafka Cluster Manager (KCM) is a lightweight DevOps-oriented platform to **monitor, manage and interact with Apache Kafka clusters** via a modern UI and powerful REST API.

KCM helps teams gain insights, visibility, and control over Kafka environments.

---

## 🚀 Quickstart with Docker Compose

```bash
git clone https://github.com/kcmhub/KCM.git
cd KCM/00_kcm_with_docker_compose
docker network create kcm-net 2>/dev/null || true
docker compose up -d
```

[![KCM Overview](https://github.com/user-attachments/assets/16821659-4598-4f5a-907e-2a5948d479ed)](https://www.youtube.com/watch?v=-MZhtvGPCMc&t)

Access:

* 🖥️ UI: [http://localhost](http://localhost)

First sign in: the user is `admin`. The compose file has no default password. At the first start the API generates a
random password and prints it once in its log:

```bash
docker logs kcm-api 2>&1 | grep "Default user created"
```

The first sign in with this password asks for a new one. To choose the password instead, set `KCM_DEFAULT_PASSWORD`
before the first start (for example `KCM_DEFAULT_PASSWORD='a-long-passphrase' docker compose up -d`, or a `.env` file
next to `docker-compose.yml`). Either way the password is only used when the `admin` user does not exist yet: it is
never reset at a restart.

At the first start the API generates its two key pairs in `00_kcm_with_docker_compose/data/keys` (`jwt/` signs the
sessions, `encryption/` protects the secrets stored in the database). Back up this directory with the database, and
never share it.

The compose file pins a KCM version (`kafkaetech/kcm-api` and `kafkaetech/kcm-ui`, always the same version). To upgrade,
back up the database and `data/keys`, set the new version on both images, then run `docker compose pull && docker compose up -d`.

### ⚠️ Upgrade to 1.8.0: the API runs as a non-root user

From 1.8.0 the kcm-api image runs KCM as the user `kcm` (uid 10001) instead of root, and has a health check
(`docker ps` shows `healthy` once KCM answers). The files written by older versions in `data/keys`, `data/files` and
the license and evaluation volumes belong to root: at startup, the container hands them over to uid 10001 once, then
runs KCM as that user. Nothing to do with this compose file.

When a mount cannot be handed over (a read only mount such as `./data/keys:ro` in a modified copy, with key files
readable by their owner only), the API keeps running as root and its log says which file to fix:

```bash
docker logs kcm-api 2>&1 | grep kcm-entrypoint
sudo chown -R 10001 ./data/keys ./data/files    # then: docker compose up -d
```

### ⚠️ Upgrade from 1.2.0 or earlier: regenerate the keys and change your secrets

Up to 1.2.0 this repository shipped a key pair in `data/keys` (`private.pem` / `public.pem`), used both to sign
the sessions and to encrypt the stored secrets. **That pair is public: consider it compromised.** Anyone could sign
a session accepted by an install that used it. From 1.2.1 the API refuses to start with it as JWT pair.

1. Update this repository (`git pull`) and keep your `data/keys/private.pem` where it is for now.
2. `docker compose pull && docker compose up -d`. At startup the API:
   * generates two new pairs in `data/keys/jwt` and `data/keys/encryption`;
   * reads the old pair through `KCM_ENCRYPT_PREVIOUS_PRIVATE_KEY` and re-encrypts every stored secret with the new
     encryption pair (log line `Key change: N secret(s) re-encrypted with the current key`).

   Every user signs in again (sessions signed with the old key are refused).
3. Check the API log (`docker logs kcm-api`): no line `secret(s) in ... encrypted with another key`.
4. Delete the old pair: `data/keys/private.pem` and `data/keys/public.pem`.
5. **Change the secrets stored in KCM at their source**, then enter them again in KCM: Kafka SASL passwords and
   JAAS configurations, Schema Registry, Kafka Connect and ksqlDB credentials, SSO client secrets, Git and
   Confluent Cloud credentials. With the old public key, anyone holding a copy of the database could read them.
6. Change the `admin` password if it is still the default one.

If your `docker-compose.yml` is a modified copy, apply the changes of the environment section below
(`KCM_KEYS_GENERATE_IF_MISSING`, `KCM_JWT_*`, `KCM_ENCRYPT_*`, `KCM_ENCRYPT_PREVIOUS_PRIVATE_KEY`) and mount
`./data/keys` writable (no `:ro`).

---

## 🧪 Examples

Ready-to-run examples to try KCM against real clusters:

| Folder | What it is |
| ------ | ---------- |
| [`00_kcm_with_docker_compose`](./00_kcm_with_docker_compose) | KCM with Docker Compose (the quick start above) |
| [`01_kafka_broker`](./01_kafka_broker) | Plain Kafka 4.4 KRaft cluster, 3 controllers + 3 brokers, no security |
| [`02_security_kafka_with_kerberos`](./02_security_kafka_with_kerberos) | Kafka with SASL GSSAPI / Kerberos, self-contained KDC |
| [`03_kafka_kraft_sasl_ssl`](./03_kafka_kraft_sasl_ssl) | Kafka 4.4 KRaft with SASL_SSL, SCRAM-SHA-512 and ACLs, with a [YouTube tutorial](https://www.youtube.com/watch?v=Yg8TvNINrqo) |
| [`04_kafka_connect_sasl_ssl`](./04_kafka_connect_sasl_ssl) | Kafka Connect 4.4 cluster (2 workers) on the cluster of 03: one user per connector, least privilege ACLs, REST Basic auth, with a [YouTube tutorial](https://www.youtube.com/watch?v=fShtSwjx698) |
| [`05_kafka_docker_listeners`](./05_kafka_docker_listeners) | Kafka 4.4 with Docker: why a client cannot connect, what `advertised.listeners` does, and the fix with two listeners, with a [YouTube tutorial](https://www.youtube.com/watch?v=OxaOsl3A7OE) |

> Run **one Kafka example at a time**: they share container names and the `kcm-net` network (`docker compose down -v` before starting another). `04` is the exception: it runs on top of `03`.

---

## ☸️ Kubernetes with Helm

The Helm chart is a public OCI artifact on Docker Hub: `oci://registry-1.docker.io/kafkaetech/kcm` (chart version = KCM version, Helm 3.8+).

```bash
# JWT key pair of the API, created once before the install
mkdir -p keys
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out keys/private.pem
openssl pkey -in keys/private.pem -pubout -out keys/public.pem
kubectl create namespace kcm
kubectl -n kcm create secret generic kcm-api-keys --from-file=keys

# KCM with the embedded PostgreSQL and Redis
helm upgrade --install kcm oci://registry-1.docker.io/kafkaetech/kcm --version 1.11.0 -n kcm   --set ingress.host=kcm.example.com   --set ui.runtimeConfig.apiUrl=http://kcm.example.com   --set ui.runtimeConfig.wsUrl=ws://kcm.example.com   --set postgres.enabled=true --set redis.enabled=true
```

The chart has no default password: the `admin` password is generated at install, `helm install` prints the command to read it. Every value is documented by `helm show values oci://registry-1.docker.io/kafkaetech/kcm --version 1.11.0`; the environment variables below go under `api.env` (the passwords under `api.secret`).

---

## ⚙️ Configuration via Environment Variables

KCM can be fully configured via environment variables. The values below are the defaults used by the **production profile** when no value is provided.

### 🔸 Core application & security

| Variable                     | Default                 | Description                                                                                                                                                                                                       |
| ---------------------------- | ----------------------- |-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `KCM_APP_PORT`               | `9090`                  | HTTP port used by the KCM API inside the container.                                                                                                                                                               |
| `KCM_COOKIE_NAME`            | `KCM_AT`                | Name of the authentication cookie that stores the access token.                                                                                                                                                   |
| `KCM_COOKIE_DOMAIN`          | ``                      | Cookie domain. Example: `.kcmhub.io` when UI and API run on subdomains.                                                                                                                                           |
| `KCM_COOKIE_MAX_AGE_SECONDS` | `86400`                 | Lifetime of the authentication cookie in seconds.                                                                                                                                                                 |
| `KCM_COOKIE_SAME_SITE`       | `Lax`                   | Since 1.4.0. SameSite of the authentication cookie. `None` only when the UI runs on another site than the API, over HTTPS.                                                                                       |
| `KCM_SESSION_CHECK_CACHE_SECONDS` | `30`               | Since 1.4.0. Seconds each API instance caches the session state of a user (account enabled, session version): a revoked session is refused everywhere within this delay.                                       |
| `KCM_LOGIN_MAX_FAILURES`     | `5`                     | Since 1.4.0. Failed password sign ins of one username from one address before a lock. 4 times more from any address lock the username for a third of `KCM_LOGIN_LOCK_MINUTES`, except from the addresses it signed in from. Since 1.8.0 the counters live in Redis: shared by the API replicas and kept across restarts. |
| `KCM_LOGIN_LOCK_MINUTES`     | `15`                    | Since 1.4.0. Duration of that lock, in minutes.                                                                                                                                                                  |
| `KCM_REDIRECT_ALLOWLIST`     | `http://localhost:4200` | Comma-separated list of the **origins of the UI** (format: `scheme://host[:port]`, no trailing slash): allowed redirects after login, and since 1.7.1 the only origins allowed to call the API and its WebSocket endpoints from a browser (CORS). When the UI and the API have different origins, as in this compose file (`http://localhost` and `http://localhost:8080`), list the address you open the UI with. Example: `https://app.kcmhub.io,http://localhost:4200` |
| `KCM_DEFAULT_REDIRECT`       | `http://localhost:4200` | Default post-login/logout redirect URL (should be one of the allowed origins or a safe same-origin path).                                                                                                         |
| `KCM_DEFAULT_USER_ENABLED`   | `true`                  | Whether to enable the built-in default admin user (intended for first setup or demos only).                                                                                                                       |
| `KCM_DEFAULT_PASSWORD`       | empty                   | Password of the default admin user, used only when that user is created. When empty (the default since 1.7.1 in this compose file) a random password is generated, printed once in the API log, and changed at the first sign in. |

### 🔸 License management

| Variable                     | Default                    | Description                                                                                                               |
| ---------------------------- | -------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `KCM_LICENSE_PATH`           | `/license/license.json`    | Path to the KCM license JSON file (typically mounted from the host, e.g. `/app/license`).                                 |
| `KCM_LICENSE_KAFKA_TOPIC`    | `__kcm_license`            | Kafka topic used to distribute license information across KCM instances.                                                  |
| `KCM_LICENSE_SIGNATURE_PATH` | `/license/license.sig`     | Path to the detached signature file used to verify license integrity.                                                     |
| `KCM_LICENSE_HISTORY_DIR`    | `/license/license-history` | Directory where license activation / usage history is stored.                                                             |

### 🔸 Encryption keys

| Variable                           | Default (compose)                  | Description                                                                                                                                                                         |
| ---------------------------------- | ---------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `KCM_KEYS_GENERATE_IF_MISSING`     | `true` (application: `false`)      | Since 1.2.1. Generates a missing JWT or encryption key pair at startup. An existing file is never replaced; a pair with only one of its two files stops the startup.                  |
| `KCM_ENCRYPT_PRIVATE_KEY`          | `/app/keys/encryption/private.pem` | Private key (PKCS#8 PEM) decrypting the secrets stored in the database. Distinct from the JWT pair since 1.2.1.                                                                       |
| `KCM_ENCRYPT_PUBLIC_KEY`           | `/app/keys/encryption/public.pem`  | Public key (X.509 PEM) encrypting the secrets stored in the database.                                                                                                                |
| `KCM_ENCRYPT_PREVIOUS_PRIVATE_KEY` | `/app/keys/private.pem` (application: empty) | Since 1.2.1. Private key of the previous encryption pair: the secrets it encrypted are still read and re-encrypted with the current pair at startup. Ignored when the file does not exist. |

### 🔸 Service account tokens (since 1.4.0)

Service accounts sign in with opaque tokens (`Authorization: Bearer kcm_sa_...`), created and revoked in
*Settings > Users > Service Accounts > Tokens* (or `POST /api/v1/users/service-accounts/{name}/tokens`).

| Variable                             | Default | Description                                                                                                     |
| ------------------------------------ | ------- | --------------------------------------------------------------------------------------------------------------- |
| `KCM_SA_TOKEN_DEFAULT_VALIDITY_DAYS` | `90`    | Validity of a new token when none is given.                                                                     |
| `KCM_SA_TOKEN_MAX_VALIDITY_DAYS`     | `365`   | Maximum validity of a token.                                                                                    |
| `KCM_SA_LEGACY_JWT_ACCEPTED`         | `false` | Service account JWTs issued before 1.4.0: refused since 1.8.0 (`true` before). Set `true` to accept them until they expire. |

### 🔸 JWT configuration

| Variable                   | Default                 | Description                                                              |
| -------------------------- | ----------------------- | ------------------------------------------------------------------------ |
| `KCM_JWT_ISSUER`           | `kcm`                   | Issuer (`iss`) claim used when generating JWT access tokens.             |
| `KCM_JWT_PERSISTENCE_MODE` | `JDBC`                  | Persistence strategy for JWT tokens (e.g. `JDBC`, `REDIS` if supported). |
| `KCM_JWT_TOKEN_VALIDITY`   | `86400`                 | JWT token validity period in seconds.                                    |
| `KCM_JWT_PRIVATE_KEY`      | `/app/keys/jwt/private.pem` | Private key used to sign JWT tokens (distinct from the encryption pair since 1.2.1). |
| `KCM_JWT_PUBLIC_KEY`       | `/app/keys/jwt/public.pem`  | Public key used to validate JWT signatures.                              |

### 🔸 File storage

| Variable             | Default | Description                                                                         |
| -------------------- | ------- | ----------------------------------------------------------------------------------- |
| `KCM_APP_FILES_PATH` | `/data` | Base directory for file storage (uploads, exports, temporary files) inside the app. |

### 🔸 PostgreSQL database

| Variable                           | Default                            | Description                                                              |
| ---------------------------------- | ---------------------------------- | ------------------------------------------------------------------------ |
| `KCM_DB_URL`                       | `jdbc:postgresql://db:5432/kcm_db` | JDBC URL for the PostgreSQL database.                                    |
| `KCM_DB_USER`                      | `kcm_user`                         | PostgreSQL username.                                                     |
| `KCM_DB_PWD`                       | `kcm_password`                     | PostgreSQL password.                                                     |
| `KCM_DB_HIKARI_MAX_POOL_SIZE`      | `20`                               | Maximum number of connections in the HikariCP connection pool.           |
| `KCM_DB_HIKARI_MIN_IDLE`           | `5`                                | Minimum number of idle connections in the pool.                          |
| `KCM_DB_HIKARI_IDLE_TIMEOUT`       | `600000`                           | Time in milliseconds before an idle connection is removed from the pool. |
| `KCM_DB_HIKARI_CONNECTION_TIMEOUT` | `30000`                            | Maximum time in milliseconds to wait for a connection from the pool.     |
| `KCM_DB_HIKARI_MAX_LIFETIME`       | `1800000`                          | Maximum lifetime in milliseconds of a connection in the pool.            |
| `KCM_DB_HIKARI_POOL_NAME`          | `KCMHikariCP`                      | Name of the HikariCP connection pool.                                    |

### 🔸 Redis cache

| Variable                  | Default | Description                                                            |
| ------------------------- | ------- | ---------------------------------------------------------------------- |
| `KCM_REDIS_CLUSTER_NODES` | ``      | Optional Redis cluster nodes definition (comma-separated `host:port`). |
| `KCM_REDIS_HOST`          | `redis` | Redis hostname.                                                        |
| `KCM_REDIS_PORT`          | `6379`  | Redis port.                                                            |
| `KCM_REDIS_DB`            | `0`     | Redis database index used by KCM.                                      |
| `KCM_REDIS_TIMEOUT`       | `2000`  | Redis connection timeout in milliseconds.                              |

### 🔸 Kafka admin client

| Variable              | Default           | Description                                         |
| --------------------- | ----------------- | --------------------------------------------------- |
| `KCM_ADMIN_CLIENT_ID` | `kc-admin-client` | Kafka `client.id` used by KCM for admin operations. |

### 🔸 Connector status history (since 1.1.0)

KCM samples the status of every connector and task of each Kafka Connect cluster and keeps the history (status history tab of a connector, availability column of the connectors list).

| Variable                                      | Default         | Description                                                                 |
| --------------------------------------------- | --------------- | --------------------------------------------------------------------------- |
| `KCM_CONNECT_STATUS_HISTORY_ENABLED`          | `true`          | Enables the sampling and the history.                                        |
| `KCM_CONNECT_STATUS_HISTORY_CRON`             | `0 2/5 * * * *` | Sampling schedule (Spring cron, 6 fields).                                   |
| `KCM_CONNECT_STATUS_HISTORY_INTERVAL_SECONDS` | `300`           | Sampling period in seconds. Keep it equal to the period of the cron above.  |
| `KCM_CONNECT_STATUS_HISTORY_RETENTION_DAYS`   | `30`            | Number of days the history is kept.                                          |

### 🔸 AI assistant, beta (since 1.1.0)

Analysis of a consumer group with a local model served by [Ollama](https://ollama.com). Disabled by default. Analyses are stored in the database and shared by every kcm-api instance.

| Variable                        | Default                  | Description                                                   |
| ------------------------------- | ------------------------ | ------------------------------------------------------------- |
| `KCM_ASSISTANT_ENABLED`         | `false`                  | Enables the assistant.                                        |
| `KCM_ASSISTANT_OLLAMA_URL`      | `http://localhost:11434` | Ollama URL, reachable from the kcm-api container.             |
| `KCM_ASSISTANT_MODEL`           | `gemma3:4b`              | Model used for the analysis (must be pulled in Ollama).       |
| `KCM_ASSISTANT_TIMEOUT_SECONDS` | `120`                    | Maximum duration of one call to the model, in seconds.        |

### 🔸 Audit event stream for SIEMs (since 1.4.1, Enterprise edition)

Every audit event can also be written on the standard output of kcm-api as one JSON line (logger `kcm.audit`, the JSON alone on the line), for a log collector feeding a SIEM. The lines never hold a secret nor the content of a message. Without an Enterprise license the stream stays off and a WARN says why at startup.

| Variable                | Default | Description                                         |
| ----------------------- | ------- | --------------------------------------------------- |
| `KCM_AUDIT_LOG_ENABLED` | `false` | Writes every audit event as one JSON line on stdout. |

Fields of a line: `schemaVersion`, `id`, `timestamp`, `action`, `status`, `actor` (`user`, `type`), `resourceType`, `resourceId`, `clusterId`, `kcmGroupId`, `durationMs`, `ip`, `userAgent`, `traceId`, `meta`, `errorMessage`. Fields may be added in later versions, never renamed or removed.

### 🔸 Retention of the history (since 1.8.0)

A daily job deletes the history older than its retention, on one API instance only. `0` keeps the rows forever. The lag history (7 days) and the connector status history (`KCM_CONNECT_STATUS_HISTORY_RETENTION_DAYS`) keep their own retention.

| Variable                                 | Default        | Description                                                         |
| ---------------------------------------- | -------------- | ------------------------------------------------------------------- |
| `KCM_RETENTION_CRON`                     | `0 30 3 * * *` | When the purge runs (Spring cron with 6 fields, time of the server). |
| `KCM_RETENTION_AUDIT_DAYS`               | `365`          | Audit events.                                                       |
| `KCM_RETENTION_SCENARIO_EXECUTIONS_DAYS` | `90`           | Finished test scenario executions and their step results.           |
| `KCM_RETENTION_TRAFFIC_DAYS`             | `180`          | Message traffic of the clusters, topics and partitions.             |

### 🔸 Consumer groups health (since 1.8.0)

The Health tab of the Consumer Groups page analyzes every group on demand. Historical signals need metrics enabled on the cluster.

| Variable                                  | Default | Description                                                                                                                         |
| ----------------------------------------- | ------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `KCM_CG_HEALTH_TIME_BUDGET_MS`            | `30000` | Time budget of one analysis of the consumer groups and, since 1.9.0, of the topic hygiene. Raise it on a large cluster, lower it behind a proxy with a shorter HTTP timeout; what is not read in time is reported as partial. |
| `KCM_CG_HEALTH_MAX_GROUPS`                | `2000`  | Groups analyzed at most; beyond that the result is truncated (first groups by name).                                                |
| `KCM_CG_STATE_OBSERVATION_RETENTION_DAYS` | `30`    | Days a group no longer listed stays in the observed states, shown in the Disappeared section of the analysis.                       |

### 🔸 Consumer group rebalances (since 1.10.0)

On the clusters with metrics enabled, KCM compares the membership of each consumer group with the previous pass and records the rebalances, shown in the Health tab of the Consumer Groups page. Only the changes between two passes are seen: several fast rebalances make one event, and nothing is known before the first pass.

| Variable                          | Default       | Description                                                                         |
| --------------------------------- | ------------- | ----------------------------------------------------------------------------------- |
| `KCM_CG_REBALANCE_CRON`           | `0 * * * * *` | When the membership is compared (Spring cron with 6 fields); `-` turns it off.       |
| `KCM_CG_REBALANCE_RETENTION_DAYS` | `30`          | Days the rebalances are kept; `0` keeps them forever.                                |
| `KCM_CG_REBALANCE_MAX_GROUPS`     | `2000`        | Groups observed at most per cluster and pass (first ones by name).                  |

### 🔸 Traffic anomalies (since 1.10.0)

On the clusters with metrics enabled, KCM learns the usual traffic of each topic for every hour of the week (messages per second, last 6 weeks of traffic history) and records the spikes and drops lasting 45 minutes: band and markers in the topic chart, Traffic anomalies card of the Dashboard, alert rule Traffic anomaly. Nothing is reported during the first 3 days; the weekly profile needs 3 weeks of history (keep `KCM_RETENTION_TRAFFIC_DAYS` at 42 days or more).

| Variable                          | Default          | Description                                                                          |
| --------------------------------- | ---------------- | ------------------------------------------------------------------------------------ |
| `KCM_TRAFFIC_ANOMALY_CRON`        | `0 5/15 * * * *` | When the traffic is compared with the baselines (Spring cron with 6 fields); `-` turns it off. |
| `KCM_TRAFFIC_BASELINE_MAX_TOPICS` | `200`            | Topics analysed at most per cluster (most messages over the last 7 days).            |
| `KCM_TRAFFIC_BASELINE_TIME_ZONE`  | empty            | Time zone of the weekly slots, for example `Europe/Paris` (empty: the JVM zone, UTC in the image). |

### 🔸 GitOps (since 1.11.0)

A Git repository registered in *As code > Repositories* is the source of the objects it declares. In `DETECT` mode KCM polls its branch and shows whether KCM holds what the head declares (applied by the CI with `POST /api/v1/iac/apply?revision=<commit>`, or marked as applied). The declarations are read from Git into memory, never copied to the database. The API container must reach the Git server (HTTPS or SSH).

Only the global administrators and the *writer* of a repository (a KCM service account named in its settings) may apply its source: a CI token that is not a global administrator must belong to the writer service account. Files and folders whose name starts with a dot (`.gitlab-ci.yml`, `.github/`) are ignored. In 1.12.0 a repository becomes a connection and its folders are attached to the platform or to one Kafka cluster; the repositories registered in 1.11.0 are re-attached from the UI.

| Variable                        | Default | Description                                                                                       |
| ------------------------------- | ------- | ------------------------------------------------------------------------------------------------- |
| `KCM_GITOPS_WORKDIR`            | empty   | Disposable cache of the bare clones, per instance (empty: `<temp dir>/kcm-gitops`).               |
| `KCM_GITOPS_MIN_POLL_INTERVAL`  | `1m`    | Lowest poll interval accepted for a repository (`30s`, `5m`, `1h`).                               |
| `KCM_GITOPS_MAX_FILES`          | `20000` | YAML or JSON files read at most under the base path; beyond, the revision is not loaded.          |
| `KCM_GITOPS_MAX_BYTES`          | `64MB`  | Bytes read at most under the base path; beyond, the revision is not loaded.                        |
| `KCM_GITOPS_FETCH_DEPTH`        | `50`    | Commits of a shallow fetch.                                                                       |
| `KCM_GITOPS_CACHE_MAX_MB`       | `256`   | Memory of the parsed declarations, per instance.                                                  |
| `KCM_GITOPS_RUN_RETENTION_DAYS` | `90`    | Days the sync runs of the repositories are kept.                                                  |

### 🔸 Drift detection of the topics declared in Git (since 1.11.0)

For the Git repositories registered in KCM, KCM compares the topics they declare with Kafka against the commit applied for each repository: declared configurations only (a broker default is never a drift), partitions and replication factor. A drifted or deleted topic shows a drift label next to its IaC badge, a drift block in the topic detail and an entry in the Drift view; the alert rule IaC drift and the MCP tool `get_iac_drift` use it. Read only: KCM changes nothing. Declarations applied with Terraform or the API without a registered repository keep `terraform plan` as their check.

| Variable                 | Default | Description                                                                      |
| ------------------------ | ------- | -------------------------------------------------------------------------------- |
| `KCM_IAC_DRIFT_INTERVAL` | `10m`   | How often the topics are compared (a duration such as `10m` or `1h`); `0` turns it off. |

### 🔸 Logs, monitoring and JVM (since 1.8.0)

Every log line of an HTTP request carries its request id: the `X-Request-Id` header of the request when it is a valid token (letters, digits, `. _ : -`, at most 128 characters), a generated one otherwise. The id is returned in the `X-Request-Id` response header and in the error bodies, and stored as the `traceId` of the audit events.

`/actuator/prometheus` exposes the JVM metrics and the KCM ones (`kcm_job_*` for the background jobs, `kcm_admin_client_*` for the calls to Kafka, `kcm_audit_events_lost_total`, `kcm_retention_deleted_total`). It is open to the global administrators, or to a scraper sending the token below as a bearer token. The state of the background jobs is also shown in *Settings > System > Background Jobs*.

| Variable                   | Default | Description                                                                                                             |
| -------------------------- | ------- | ----------------------------------------------------------------------------------------------------------------------- |
| `KCM_LOG_FORMAT`           | `text`  | `json`: one JSON object per line (Elastic Common Schema, with `requestId`), for a log collector.                        |
| `KCM_METRICS_SCRAPE_TOKEN` | (none)  | Token of the Prometheus scraper, at least 32 characters (for example `openssl rand -hex 32`). Opens `/actuator/prometheus` only. Set it in a `.env` file. |
| `JAVA_OPTS`                | (none)  | Extra JVM flags. With a memory limit on the container, the heap is 75% of it.                                           |

### 🔸 KCM as code secrets (since 1.6.0, Team and Enterprise editions)

KCM groups, Kafka clusters and their connections declared as code never hold a secret: they reference a file of a directory that kcm-api reads (`passwordFrom: { file: payments-sasl-password }`). Mount the directory read only and set the variable; a secret not referenced keeps the value entered in the UI.

| Variable              | Default | Description                                                        |
| --------------------- | ------- | ------------------------------------------------------------------ |
| `KCM_IAC_SECRETS_DIR` | (none)  | Directory of the secret files referenced by the KCM as code declarations. |
| `KCM_IAC_SECRETS_GROUP_PREFIXES` | (none) | Since 1.11.0: files given to one KCM group by name prefix, `group=prefix[,prefix...][;group=...]` (a group by its name or its uid, e.g. `prod=prod-;sandbox=sbx-`). Only the objects of that group reference them. |

---

## 📦 Docker Images

| Service  | Image                                                               |
| -------- | ------------------------------------------------------------------- |
| Backend  | [`kafkaetech/kcm-api`](https://hub.docker.com/r/kafkaetech/kcm-api) |
| Frontend | [`kafkaetech/kcm-ui`](https://hub.docker.com/r/kafkaetech/kcm-ui)   |
| Helm chart | [`kafkaetech/kcm`](https://hub.docker.com/r/kafkaetech/kcm) (`oci://registry-1.docker.io/kafkaetech/kcm`) |

---

## 🔐 License

KCM is **not open source**. It is proprietary software, free to start with:

* 🆓 **Community**: free forever, 2 Kafka clusters, 1 user.
* 💳 **Starter**, **Team** and **Enterprise** add clusters, users and modules: see the [editions and prices](https://kcmhub.io/pricing.html).
* 🧪 Every edition can start with a **30-day Enterprise trial**.
* 📬 Questions? Contact **[contact@kcmhub.io](mailto:contact@kcmhub.io)**.
* 🎓 **Students** may receive a **free 6-month license** by emailing a valid student ID to the same address.

See [`LICENSE.txt`](./LICENSE.txt) for full terms.

---

## 📬 Links

* 🔗 [UI Docker Image](https://hub.docker.com/r/kafkaetech/kcm-ui)
* 🔗 [API Docker Image](https://hub.docker.com/r/kafkaetech/kcm-api)
* 🔗 [Helm chart](https://hub.docker.com/r/kafkaetech/kcm)
* 🌍 [Official Website](https://www.kcmhub.io)
* 📁 [Repository](https://github.com/kcmhub/KCM)

---

## 🤝 Contributing / Feedback

You can open issues or feedback directly on our GitHub repo. We also welcome feature suggestions, bug reports, and license requests.

📮 For private requests or free license keys, please contact [contact@kcmhub.io](mailto:contact@kcmhub.io).

---

**© 2024-2026 ELITE-TECH. All rights reserved.**
