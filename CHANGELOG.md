# Changelog

The bundle follows SemVer; its version is the tag of this repository, and the image versions it defaults to are in
`compose.yaml` (`MCP_GATEWAY_VERSION`, `MCP_BROKER_VERSION`, `MCP_PORTAL_VERSION`). Newest first.

## Unreleased

Release wave 3.0.0, for a customer test from the offline packages: the images are `3.0.0-SNAPSHOT` builds that exist only locally and in
the packages. The release pins released versions by digest again.

- Defaults move to gateway, credential broker, portal and the GitLab example server `3.0.0-SNAPSHOT`, with `pull_policy: never` in their services;
  `scripts/check-image-pins.sh` accepts a SNAPSHOT tag only with that policy (and requires a digest on every chart version) and
  `scripts/pin-images.sh` removes it when it writes digests. The Helm chart keeps gateway 2.1.0, broker 2.2.0 and portal 2.2.0, and refuses to render a version without a digest.
- `connector.yaml`: the connector of foreign MCP servers (`ghcr.io/aiwcorpo/mcp-connector:3.0.0-SNAPSHOT`) as an optional overlay, on the
  `servers` network and a network of its own for the way out, with a certificate of the internal CA (`init` issues `mcp-connector` on every
  install) and `MCP_CONNECTOR_URL` set for the gateway. README: Foreign MCP servers.
- Gateway 3.0.0 settings in `.env`: `MCP_DEPLOYMENT_PROFILE=enterprise`, `MCP_ADMIN_MFA_MAX_AGE_CAP=300`, `MCP_BROKER_CONTRACTS_VERSION=8.0.0`,
  `MCP_CONNECTOR_URL`, and the optional `MCP_CONFIRMATION_FLOOR`, `MCP_CONFIRMATION_DEFAULT`, `MCP_CONFIRMATION_USER_CHOICE`,
  `MCP_DESCRIPTION_AUTO_ACCEPT_ALLOWED`, unset by default so that nothing changes for an upgrade. README: Configuration of gateway 3.0.0.
- README: Upgrade from 2.x (back up, broker and gateway with migrations V19 to V22, connector, portal, servers; agents need `allowedAgentClients`).

- Keycloak can broker an external identity provider: it joins the `egress` network, `init` writes `certs/company-ca.crt` as a PEM file for it and `compose.yaml` sets `KC_TRUSTSTORE_PATHS`. README: External identity provider.
- New, unreleased: the Helm chart `charts/mcp-platform` (version 0.1.0) runs the gateway with a HorizontalPodAutoscaler, the credential
  broker, the portal and nginx on Kubernetes, with PostgreSQL, Redis, Keycloak and OpenBao supplied by the operator and every secret
  referenced by name. It carries the image versions of `compose.yaml`; `scripts/check-chart.sh`, part of `scripts/verify.sh`, fails when
  they or the copies of `nginx/` and `portal/iga-catalog.yaml` drift. Tested on a single-node kind cluster, not on OpenShift. NetworkPolicies (default on) let only the nginx pods reach the HTTP ports of the portal and the gateway.

## 2.2.0 - 2026-11-19

Hardening release: container log rotation, empty DNS search lists for the gateway and broker, a fresh OTP for the realm's administration console.
Defaults move to gateway 2.1.0, broker 2.2.0, portal 2.2.0 and the GitLab server 2.0.1, which carry the 2026-11-13 audit fixes.

- Defaults moved to gateway 2.1.0, broker 2.2.0, portal 2.2.0 and, in `servers.example.yaml`, the GitLab server 2.0.1, each pinned by tag and digest.
- Breaking: the portal image runs as uid and gid 10001 (it ran as 100:101 in 2.1.0), and outside the `dev` profile it refuses to start when its
  keystore is readable by all users. `init/init.sh` now writes the portal's client certificate directory (`pki/certs/mcp-portal-bff`) and the
  files under `portal/env` as 10001:10001 (keystore and key 0400, passwords 0400), and it chowns them at every run, so a bundle installation needs no
  manual `chown`: `docker compose pull && docker compose up -d` runs `init` before the new portal starts. `./portal/iga-catalog.yaml` is
  mounted from the host and must stay readable by others (0644, as in the repository). Only a deployment that mounts its own files into
  the portal needs to act, in its deploy directory before pulling the image:

    ```bash
    sudo chown 10001:10001 certs/keystore.p12 certs/truststore.p12
    sudo chmod 0640 certs/keystore.p12
    chmod 0600 portal.env
    ```

  The `certs` directory must stay searchable by uid 10001 and every other mounted file (`iga-catalog.yaml`, a JVM trust store, the public TLS
  certificate and key) readable by it.
- Gateway 2.1.0: a tool of risk `UPDATE` needs the code of the authenticator app on every call, as a `DESTRUCTIVE` one did, so users of such tools
  must have registered an authenticator in the portal. One user may hold 20 open streams per gateway instance (`MCP_MAX_OPEN_STREAMS_PER_USER`);
  a shared service account behind several clients can reach it and then gets `429`. Migration `V16` runs at the first start. After the first
  start, check the tools whose manifest names an `additionalGroup`: an approval before 2.1.0 could drop the group requirement.
- Credential broker 2.2.0: a user may write a secret (`PUT /v1/connections/{system}/secret`) 10 times a minute; more gets `429 rate_limited`
  with `Retry-After`.
- The gateway and the credential broker have no DNS search domains (`dns_search: ["."]`), so the glibc resolver no longer retries their store
  names (`postgres`, `redis`, `broker-postgres`, `broker-redis`) under the host's search domains when Docker cannot answer them. After the
  upgrade, `/etc/resolv.conf` in both containers shows no `search` line.
- `keycloak-config` sets the Minimum ACR value `mfa` on the client `security-admin-console` of the realm `mcp`, so the realm's administration
  console asks for the OTP at every login instead of reusing an SSO session. `keycloak-config` runs once, so an existing installation sets
  it by hand: realm `mcp`, Clients, `security-admin-console`, Advanced, Minimum ACR value `mfa`.
- Every service of `compose.yaml` and `servers.example.yaml` logs with the `json-file` driver, `max-size` 10m and `max-file` 3 (30 MB per
  container), so the disk under the Docker data root no longer depends on the daemon's log options. A `logging` key in compose overrides a
  daemon-wide driver such as journald or fluentd for these containers; remove the block if you ship logs through the daemon's driver.

## 2.1.0 - 2026-11-17

- The aiwcorpo images are pinned by digest like the third-party ones: the defaults are `<tag>@<digest>` (gateway 2.0.1, broker 2.1.0,
  portal 2.1.0). A value in `.env` replaces the whole default, so `MCP_GATEWAY_VERSION=2.0.1-local` still runs a local image, now
  without a digest. A registry copy whose digest differs needs the plain tag. `scripts/pin-images.sh` writes the digests at a release.
- `servers.example.yaml` is the GitLab server (`ghcr.io/aiwcorpo/mcp-server-gitlab`, serverId `mcp-gitlab`, system `gitlab`) instead of
  the never published `mcp-server-example`: `MCP_GITLAB_URL` replaces `MCP_EXAMPLE_URL`, `MCP_GITLAB_VERSION` and `MCP_GITLAB_MEM_LIMIT`
  replace the `MCP_EXAMPLE_*` ones, and the credential type is `user-secret` (a GitLab personal access token; `user-oauth` needs an OAuth client). The image is pinned by digest too
  (2.0.0). README, "Add an MCP server", uses the new names; an existing `servers.yaml` that is a copy of the old file keeps working only
  with an image you built yourself.
- `compose.offline.yaml` (moved here from `mcp-platform-offline`): the same images by tag without digest, for images loaded with
  `docker load`; use `COMPOSE_FILE=compose.yaml:compose.offline.yaml`. It sets `pull_policy: never`: a missing image is an error, not a pull by tag. CI checks that it names the same images as
  `compose.yaml` and that every service has that policy.
- The OpenBao provisioner can no longer write policies or role settings: its token was root in practice. The policies
  `mcp-provisioner` and `mcp-credential-broker` and the broker's AppRole settings are written with the root token only (first start,
  and the new `docker compose run --rm openbao-recover`); provisioning compares them with the release and prints `FAIL` with the
  recover hint when they differ. `openbao-recover` replaces an expired or lost provisioner token (OpenBao 2.6+ makes root tokens only
  through an authenticated endpoint, so `openbao/run.sh` restarts the server with a loopback listener for the length of the command,
  at most 10 minutes). An installation from before this change narrows the policy itself at the first provisioning after the upgrade
  and needs no recover run; a later release that changes the policies does. The broker policy gains create and update on
  `secret/data/mcp/service-accounts/*` (keys written from the portal) and delete of their metadata.
- After unpacking a new package run `docker compose up -d --force-recreate openbao-unseal`: the service runs `init/init.sh` from a bind
  mount and keeps the old script until it is recreated (README, Upgrade). `openbao-unseal` provisions again after any restart.
- README: a "Try it locally" section with mkcert (TLS stays on for a local run), and an opening that says what the platform does, with
  a portal screenshot and the list of repositories.
- The `stub` profile of `servers.example.yaml` and the README steps and comments that sent readers to the private `mcp-e2e` repository are
  removed; the profile mounted a jar only that repository could build.
- CI (`.github/workflows/ci.yml`, `scripts/verify.sh`): renders `compose.yaml` alone and with `servers.example.yaml`, parses and
  shellchecks the scripts, requires a digest on every image (no exceptions) and rejects no-break spaces and typographic quotes.
- Added `LICENSE` (Apache-2.0), `NOTICE`, `SECURITY.md`, issue templates (questions go to Discussions, vulnerabilities to private
  reporting), `AGENTS.md` and `CONTRIBUTING.md`.
- Defaults moved to gateway 2.0.1 (MCP 2026-07-28 fields `ttlMs` and `cacheScope`), broker 2.1.0 and portal 2.1.0 (service account keys
  written from the portal, CC-251, on `mcp-contracts` 7.1.0). Portal 2.1.0 needs broker 2.1.0.
- nginx limits (security audit 2026-11-13): POSTs to the Keycloak login forms one every 2 s per client address with a queue of 5,
  portal login start and callback 60 a minute per address with a burst of 30, at most 50 open requests per address; the rest get 429
  (503 for the open-request limit). Token requests and other portal calls are not counted.
- Keycloak locks an account for 30 s after 20 failed logins in a row, longer for further failures up to 5 minutes; fast failures alone no
  longer lock (both realms). An installation from before this change sets it in the console (README, Upgrade).
- nginx reaches Keycloak, the gateway and the portal at fixed addresses on the network `edge` (`MCP_EDGE_PREFIX`, default `172.16.231`)
  instead of resolving names per request, so a stopped upstream always gives 502. Upgrade with `docker compose down` once, so that
  Compose recreates the network with its subnet; pick another prefix when `172.16.231.0/24` is in use on the host.
- The nginx tmpfs is bounded to 256 MiB and the service has a memory limit (`NGINX_MEM_LIMIT`, default 512 MiB).
- `tests/`: proxy and Keycloak tests for these limits (`tests/run.sh`, needs Docker).

## 2.0.0 - 2026-11-09

First release of the bundle: nginx on 443 with a redirect on 80, Keycloak with the production realm and one first administrator,
OpenBao, the gateway, the credential broker and the portal, each with its PostgreSQL or Redis. `init` generates the internal CA,
certificates, passwords and keys and is idempotent; `keycloak-config` runs once; `servers.example.yaml` adds an MCP server.

- Only nginx publishes ports. The mTLS port of the gateway is no longer published and servers need no certificate from the internal CA
  (CC-249): the gateway pulls the manifest from the server's address, and an administrator approves the connection in the portal.
- The Keycloak consoles are open behind an OTP instead of a network list; step-up is refused to a user without an OTP, and the OTP is
  enrolled at the first login. The realm import takes only the group `mcp-platform-admin`.
- The broker has its own outbound trust store: its client trust store holds only the internal CA, and `company-ca.crt` goes to the
  outbound store and the JVM trust stores.
- nginx starts only after `keycloak-config` succeeded. `MCP_PUBLIC_ORIGIN` names another port or origin; the README describes the broker
  warning at the first start, the platform on one computer without a domain, and every step of `keycloak-config` for the manual path.
- Security review fixes: hardened containers (`cap_drop: [ALL]`, `no-new-privileges`, read-only root for Java), internal-only networks
  except `public` and `egress`.
- `.gitattributes` keeps LF endings in a Windows checkout, since the scripts run in Linux containers.
