# MCP Platform

A self-hosted MCP gateway for a company. Claude Code and other MCP clients use one address, `https://<domain>/mcp`. Every user
signs in with their own account and an OTP, and the gateway calls the systems behind it with that user's credentials: a personal
token, OAuth, token exchange or a service account, kept in OpenBao by the credential broker. An administrator approves each tool
definition and every later change to it, decides with Cedar policies which groups may call which tools, and can stop a server or a
single tool with a kill switch. Destructive tools wait for a code from the user's authenticator app. Every call ends up in the
audit log.

![The portal: the servers of one user, the sign-in each needs, its tools with the groups that may call them](docs/portal-servers.png)

Documentation: [mcp.aiwcorpo.pl](https://mcp.aiwcorpo.pl/).

| Repository | What |
| --- | --- |
| this one | Compose project of the whole platform |
| [mcp-gateway](https://github.com/aiwcorpo/mcp-gateway) | the MCP endpoint: OAuth, policies, approvals, audit |
| [mcp-credential-broker](https://github.com/aiwcorpo/mcp-credential-broker) | per-user connections to the systems behind the gateway |
| [mcp-portal](https://github.com/aiwcorpo/mcp-portal) | self-service portal for users and administrators |
| [mcp-contracts](https://github.com/aiwcorpo/mcp-contracts) | OpenAPI, JSON Schema, Cedar schema and test vectors shared by the components |
| [mcp-server-jira](https://github.com/aiwcorpo/mcp-server-jira), [-confluence](https://github.com/aiwcorpo/mcp-server-confluence), [-gitlab](https://github.com/aiwcorpo/mcp-server-gitlab), [-opensearch](https://github.com/aiwcorpo/mcp-server-opensearch), [-servicedesk](https://github.com/aiwcorpo/mcp-server-servicedesk) | MCP servers for those systems |
| [mcp-server-template](https://github.com/aiwcorpo/mcp-server-template), [mcp-starter-lib](https://github.com/aiwcorpo/mcp-starter-lib) | a new MCP server of your own |
| [mcp-server-adapter](https://github.com/aiwcorpo/mcp-server-adapter) | a third-party MCP server behind the gateway |
| [mcp-platform-offline](https://github.com/aiwcorpo/mcp-platform-offline) | image packages for hosts without internet access |

## Try it locally

The platform on your own computer, with a certificate your browser and Claude Code trust, no domain needed. It runs on macOS or
Windows with Docker Desktop and on Linux with Docker Engine (8 GiB of memory for Docker). The name is `mcp.localhost`, which browsers
and Node resolve to the loopback address. For an MCP server of your own on the same computer, see
[Platform and server on one computer, without a domain](#platform-and-server-on-one-computer-without-a-domain).

1. Install [mkcert](https://github.com/FiloSottile/mkcert), a tool that makes a local CA and certificates signed by it:
    - macOS: `brew install mkcert`
    - Windows: `winget install FiloSottile.mkcert`, or `choco install mkcert`, or `scoop install mkcert`
    - Linux: your distribution's package, or the binary from the mkcert releases page. For Firefox also install `certutil`
      (`libnss3-tools` on Debian and Ubuntu).
2. In the directory of this repository, make the mkcert CA trusted by your system and browsers (it asks for your password or an
   administrator confirmation):

    ```bash
    mkcert -install
    ```

3. Make the certificate for `mcp.localhost` and give the platform the CA that signed it. In a shell on macOS or Linux:

    ```bash
    mkcert -cert-file certs/tls.crt -key-file certs/tls.key mcp.localhost
    cp "$(mkcert -CAROOT)/rootCA.pem" certs/company-ca.crt
    cp platform.env .env
    ```

    In PowerShell:

    ```powershell
    mkcert -cert-file certs\tls.crt -key-file certs\tls.key mcp.localhost
    Copy-Item "$(mkcert -CAROOT)\rootCA.pem" certs\company-ca.crt
    Copy-Item platform.env .env
    ```

    `init` needs `company-ca.crt` next to the certificate, because the mkcert CA is not a public one. Keep `rootCA-key.pem` in the
    same mkcert directory private: whoever has it can issue certificates that your computer trusts.

4. In `.env` set the name and keep the platform on the loopback address:

    ```text
    MCP_DOMAIN=mcp.localhost
    MCP_BIND=127.0.0.1
    ```

    If port 443 or 80 is taken, also set other ports and the matching origin, for example:

    ```text
    MCP_HTTPS_PORT=8443
    MCP_HTTP_PORT=8080
    MCP_PUBLIC_ORIGIN=https://mcp.localhost:8443
    ```

5. Start, and wait a few minutes until `docker compose ps` shows every service healthy:

    ```bash
    docker compose up -d
    ```

    When `init` stops the start, `docker compose logs init` names the problem (a missing file in `certs/`, a certificate that does
    not name `mcp.localhost`, a missing `company-ca.crt`).

6. Read the initial password of `mcp-admin`:

    ```bash
    docker compose run --rm init show admin-password
    ```

    Open `https://mcp.localhost/` (with `:8443`, or your port, when you set one), sign in as `mcp-admin`, then set a new password and
    an OTP in an authenticator app.

7. Connect Claude Code. It runs on Node, which does not read the system trust store, so point it at the mkcert CA before it
   starts. On macOS or Linux (put the line in `~/.zshrc` or `~/.bashrc` to keep it):

    ```bash
    export NODE_EXTRA_CA_CERTS="$(mkcert -CAROOT)/rootCA.pem"
    ```

    In PowerShell, for the current window, and with `setx` for every window opened later:

    ```powershell
    $env:NODE_EXTRA_CA_CERTS = "$(mkcert -CAROOT)\rootCA.pem"
    setx NODE_EXTRA_CA_CERTS "$(mkcert -CAROOT)\rootCA.pem"
    ```

    Then add the server (with your port after the name when you set one). The two flags name the client that the bundle registers
    for Claude Code and its fixed callback port (`MCP_CLAUDE_CODE_CALLBACK_PORT`, 33418 by default), which must be free while you
    sign in. Then sign in with `/mcp` inside `claude`:

    ```bash
    claude mcp add --transport http --client-id claude-code --callback-port 33418 platform "https://mcp.localhost/mcp"
    ```

    The portal page "MCP address" shows the same command for your installation.

To remove the installation: `docker compose down -v` deletes its containers and all its data. `mkcert -uninstall` takes the CA out of
the system trust store again.

## On one Docker host

Gateway, credential broker, portal, Keycloak and OpenBao with their databases, behind one nginx, as one Compose project on one Linux
host. Only nginx publishes ports: 443 for all user traffic and 80, which redirects to https. Every internal certificate, password
and key is generated on the first start and kept in Docker volumes. MCP servers are added afterwards (see below).

## Prerequisites

- Linux, Docker Engine 26 or newer with Compose v2.23 or newer (volume subpaths), 8 GiB of memory.
- A DNS name for the platform, for example `mcp.corp.test`, pointing at the host. The same name serves the portal (`/`), the gateway
  (`/mcp`), and the identity provider (`/auth`), so no second host name is needed.
- A certificate for that name from your company CA or a public CA: the chain in `certs/tls.crt`, the key in `certs/tls.key`. When the
  CA is not a public one, its certificate goes in `certs/company-ca.crt`.
- Access to the images (`ghcr.io/aiwcorpo`, Docker Hub, quay.io), or your own registry (below). Not needed when you install from the
  offline packages of `mcp-platform-offline`, which carry the images.
- Docker address pools with room for 9 networks (10 with the connector): the Compose project creates that many. When the pools are
  used up, `docker compose up` stops with `all predefined address pools have been fully subnetted`; see "Docker networks" below.

## Install

1. Put `tls.crt`, `tls.key` and, if needed, `company-ca.crt` in `certs/`. Without mkcert or a company CA, see "Certificate with
   openssl" under Certificates.
2. Copy the environment template and fill in the domain:

    ```bash
    cp platform.env .env
    # edit .env: MCP_DOMAIN=mcp.corp.test
    ```

    On an https port other than 443 also set `MCP_PUBLIC_ORIGIN=https://<domain>:<port>`; without it the addresses the platform hands
    out (and the redirect from port 80) drop the port.

3. Start:

    ```bash
    docker compose up -d
    ```

The `init` service runs first on every start. It checks the certificate (it names the domain, the key fits, the chain verifies
against `company-ca.crt` or a public CA), generates what is missing, and stops the start with the reason when something is wrong:

```console
$ docker compose logs init
ok    nginx certificate for mcp.corp.test, signed by the company CA in certs/company-ca.crt
new   internal CA /secrets/pki/ca/ca.crt (valid 10 years)
...
ok    configuration, certificates and secrets are in place
```

A second `docker compose up -d` changes nothing: `init` keeps every generated value. The first start takes a few minutes (the gateway
and the broker wait for Keycloak and OpenBao); on it `gateway-init` may print `warn  broker ...: connection refused`, because the
broker is still starting.

4. The first platform administrator is `mcp-admin` (`MCP_ADMIN_USERNAME`). Its initial password is in the `secrets` volume, never in a log:

    ```bash
    docker compose run --rm init show admin-password
    ```

    Open `https://<domain>/auth/realms/mcp/account`, sign in, and Keycloak asks for a new password and for an OTP (a code from an
    authenticator app). Then `https://<domain>/` is the portal. The administration of servers and policies asks for a fresh login with the OTP.

Platform administrators (group `mcp-platform-admin`) manage users and groups in the console of their own realm,
`https://<domain>/auth/admin/mcp/console/`, signing in with their usual account and a fresh OTP (the console takes no older login). The bootstrap account of the master realm
(`docker compose run --rm init show keycloak-admin`) is for emergencies: the one-time `keycloak-config` service
(`keycloak/configure.sh`) makes it enroll an OTP at its next login and gives the master realm the password policy and lockout of the
realm `mcp`, with an OTP as a default required action for any administrator created there. Whoever signs in first with the bootstrap
password enrolls that OTP, so do it right after the installation.

Both consoles are open to every network, because every administrator there needs an OTP. To narrow them, list your networks in
`nginx/keycloak-admin-allow.conf` (`allow <network>;` lines, then `deny all;`) and run `docker compose restart nginx`. The rule
also covers matrix-parameter variants such as `/auth/admin;x/`.

`keycloak-config` runs once and keeps a marker in the volume. nginx starts only after it succeeded, because the open consoles rely on
the OTP it requires. If the bootstrap account already had an OTP before it ran, it cannot sign in and says so, and nginx stays down.
Then start nginx alone (`docker compose up -d --no-deps nginx`) and do its steps by hand in the consoles: in the realm `mcp`, the client roles `query-groups`, `query-users`, `view-users`
and `manage-users` of `realm-management` for the group `mcp-platform-admin` and the Minimum ACR value `mfa` of the client
`security-admin-console`; in the realm `master`, brute force detection with 20
failures, wait increment 30 s, max wait 300 s, quick login check 0 ms and minimum quick login wait 0 s, the password policy
`length(12)`, `notUsername`, `passwordHistory(5)`, the required action Configure OTP enabled and set as default action, and an OTP on
every administrator. Only then `docker compose run --rm keycloak-config mark-done`, which records that
the run is no longer needed and checks nothing; from then on `docker compose up -d` starts nginx as usual.

### Users and the two authenticators

A user without an OTP enrolls one at the first login (CONFIGURE_TOTP is a default required action of the realm). From then on the OTP is
asked after the password at every login, for every client including the AI clients, and before any required action: someone who knows
only the password cannot reach the OTP setup page, neither through the account console nor through an application-initiated action
(`kc_action=CONFIGURE_TOTP`), so cannot add a second OTP of their own. Step-up, which the administration and the portal's Authenticator
need, takes the OTP entered in the same authentication (a step-up with `max_age=0` always authenticates again, so an OTP from an earlier
login in the same SSO session never counts), or asks for it and refuses a user who has none: it never offers enrollment, so a password alone cannot
reach the level `mfa`. A user therefore has two entries in the authenticator app: the OTP of the login, and the platform
Authenticator that the portal registers for confirming destructive actions.

Passwords need 12 characters and may not equal the user name or e-mail, the last 5 passwords cannot be reused, and an account is locked
for 30 s after 20 failed attempts in a row, longer for every further 20, at most 5 minutes (`passwordPolicy` and the brute force
settings of the realm). Fast failures alone do not lock (the quick login check is off), so a few wrong passwords sent at once
cannot lock out a known administrator name; nginx spaces login posts from one address to one every 2 s.

Residual risk: until the first login, whoever knows a user's initial password enrolls the OTP. Give initial passwords out of band, or
federate the users from your company directory (Keycloak, User federation) so that no initial password exists. Users get access to
a system through groups (`mcp-<system>-read` and so on, the names the policies of the server use). The realm in
`keycloak/realm-mcp.json` defines only `mcp-platform-admin`: create the groups of a server in the console when you add it.

## What runs

| Service | What | Networks |
| --- | --- | --- |
| `nginx` | TLS, routes `/auth`, `/api`, `/mcp`, `/s/`, `/.well-known/mcp-jwks.json`, `/`; publishes 443 and 80 | public, edge, servers |
| `keycloak`, `keycloak-postgres` | identity provider, production mode, realm `mcp` | edge, keycloak-stores |
| `gateway`, `gateway-postgres`, `gateway-redis`, `gateway-redis-replica` | MCP gateway (the replica is required in production) | edge, servers, egress, gateway-stores |
| `mcp-credential-broker`, `broker-postgres`, `broker-redis` | credential broker | edge, secrets, broker-stores, egress |
| `openbao`, `openbao-unseal` | secret store | secrets (reachable by the broker only) |
| `openbao-recover` | one-off, `docker compose run --rm` only (profile `recover`): new provisioner token | network of `openbao` |
| `portal` | BFF with the single-page application | edge |
| `mcp-connector` | only with `connector.yaml`: connector of foreign MCP servers | servers, connector-egress |
| `init`, `gateway-init` | one-shot setup (the second one is the gateway's own `init` command) | |

`gateway-init` writes the files it shares with the gateway's PostgreSQL and Redis (their passwords, the Redis configuration and ACL) as mode 0640 in group 10001, the fixed group of the gateway image, and the Redis ACL holds only password hashes. The two gateway Redis services join that group (`group_add` in `compose.yaml`) and `init` keeps the directories at 0750 for owner and group. A gateway image built before that group id was fixed runs with gid 999 and does not fit this layout.

All networks are internal except `public` (nginx) and `egress` (the broker, for the systems behind it, the gateway, for servers on other hosts, and Keycloak, for an external identity provider). The gateway, broker and portal
reach Keycloak at `https://keycloak.internal:8443` with a certificate of the internal CA, so token checks and token exchange never
depend on the public certificate; the domain name also resolves to nginx inside Docker. Tokens carry the public issuer
`https://<domain>/auth/realms/mcp`.

## Traffic

| From | To | Port | What |
| --- | --- | --- | --- |
| users, AI clients | platform host | 443 (80 redirects) | portal, `/mcp`, `/auth` |
| MCP server (any host) | platform host | 443 | `/.well-known/mcp-jwks.json`, the gateway's public keys |
| platform host (gateway) | MCP server host | the server's port (8443 by default) | manifest, policy data, tool calls |
| platform host (broker) | systems behind it | 443 | token checks and OAuth of the systems |
| MCP server host | its backend system | 443 | the system's API |

The platform host publishes nothing but 443 and 80. Both hosts need DNS and NTP, and the server host must resolve the platform's domain
to the platform host. Nothing else crosses: no client certificate on either side, no token handed out by hand, no pipeline.

## Add an MCP server

The author of the server runs it, the operator of the platform adds its address and approves. Nothing is issued on the platform side
for the server, and the gateway pulls everything (the certificate, the manifest) and pushes the policy data itself.

The example is the GitLab server (`mcp-server-gitlab`), inside this Docker.

1. Copy `servers.example.yaml` to `servers.yaml`, adapt it, and add it to `.env`:

    ```bash
    COMPOSE_FILE=compose.yaml:servers.yaml
    MCP_GITLAB_URL=https://gitlab.corp.test                # the GitLab instance root, https, without /api/v4
    ```

    The server speaks plain http on the internal `servers` network (`MCP_PLAIN_HTTP=true`), keeps its state in a volume, and fetches the
    gateway's keys from `https://<domain>/.well-known/mcp-jwks.json`. That name reaches nginx through its alias on the `servers` network, so
    the server needs the JVM trust store that the bundle builds (public CAs, internal CA, `certs/company-ca.crt`); `servers.example.yaml`
    mounts it.

    Then `docker compose up -d`.

2. Add it. The portal (Administration, Servers) or the admin APIs do the same; the calls need a token of a fresh login with OTP
   (`auth_time` within 5 minutes, `acr` `mfa`) and the portal's client certificate, so the portal is the easy way. In order:
    1. Broker, system: `PUT /v1/admin/systems/gitlab` (`baseUrl` the GitLab instance, `adapter` `gitlab`, `supportedTypes` and `defaultType`
       `user-secret`, `secretScheme` `Bearer`). Each user then connects a GitLab personal access token in the portal. `user-oauth` is
       possible too (add it to `MCP_ACCEPTED_CREDENTIAL_TYPES` and to the system); it needs an OAuth application registered in GitLab and
       the `oauth` block of the system, described in `deploy/README.md` of `mcp-server-gitlab`.
    2. Gateway, server: "Add server" with the address `http://mcp-gitlab:8443/mcp` and "allow plain http" (`POST /admin/v1/servers` with
       `{"internalUrl": "http://mcp-gitlab:8443/mcp", "allowPlainHttp": true}`). Plain http is for servers on the platform's own Docker
       network only; without the flag the gateway refuses the address (`plain_http_not_allowed`). The gateway pulls the manifest and the
       server appears as `pending_approval`. The `serverId` (`mcp-gitlab`) comes from the manifest.
    3. Approve the connection (fresh OTP): for plain http there is nothing to compare. Then the policies (`POST .../policies/approve` with the
       pending `policiesHash`) and the tools. Every tool waits for an administrator, the read-only ones too. Every later change of a policy
       or a tool (the gateway pulls the manifest again every minute or so, and on "refresh") is pending again: while the policies are
       `pending_approval` the tools of the server are hidden and refused (`tool_disabled`), until an administrator approves the change.
    4. Groups of the system in Keycloak, and the scope mapping (Administration, Scope mapping).

   The broker calls the base URL of the system only to check a token (`whoami`) and for OAuth, and requires https for it.

An address that resolves to loopback, link-local (including `169.254.169.254`), unspecified or multicast is refused when it is added and
again before every connection of the gateway; private ranges are allowed.

### Remove an MCP server

1. `DELETE /admin/v1/servers/mcp-gitlab` in the gateway (its tools leave every `tools/list`; approvals, policies and scope mapping
   entries go with it), and `DELETE /v1/admin/systems/gitlab` in the broker (the users' connections and the client secret go with it).
2. Remove the service from `servers.yaml` and run `docker compose up -d --remove-orphans`, or `docker compose rm -sf mcp-gitlab`.

The same address can be added again afterwards.

### MCP server on another host

The author starts the server from the `deploy/` directory of the server's repository. The platform is not touched.

1. On the server host, fill in `mcp-gitlab.env` (`MCP_GATEWAY_JWKS_URI=https://<domain>/.well-known/mcp-jwks.json`, `MCP_CONNECT_URL`, the URL of the
   backend system) and run `docker compose up -d`. Without a certificate of its own the server generates a self-signed one on its first
   start, keeps it in its state volume and logs the fingerprint:

    ```bash
    docker compose logs mcp-gitlab | grep event=tls_certificate
    # event=tls_certificate source=generated fingerprint=sha256:9f2c...e1 detail="..."
    ```

   The server host must reach `https://<domain>` on 443 and open the server's port (8443) to the platform host only. When the certificate of
   the platform comes from a company CA, the JVM of the server must trust it to fetch the keys: a trust store with that CA
   (`JAVA_TOOL_OPTIONS=-Djavax.net.ssl.trustStore=<file> -Djavax.net.ssl.trustStoreType=PKCS12 -Djavax.net.ssl.trustStorePassword=<password>`
   in `mcp-gitlab.env`, the file mounted into the container).
2. The author gives the operator the address, `https://<host name or IP>:8443/mcp`, and the fingerprint.
3. The operator adds the address in the portal (Administration, Servers, "Add server", fresh OTP). The gateway connects, reads the
   certificate, pulls the manifest, and shows a card with the system, the certificate (subject, issuer, names, validity, fingerprint) and the
   tools and policies. The operator compares the fingerprint on the card with the one from the server log and approves the connection:
    - a certificate that a CA trusted by the gateway signed, for the host name of the address, is trusted as `ca`: renewals need nothing;
    - any other certificate, a self-signed one included, is pinned by its fingerprint. If the server later presents another certificate it
      becomes unreachable (`certificate_changed`) and the portal shows the new fingerprint for approval.
4. System in the broker, policies, tools, groups and scope mapping as for a server on the platform host (Add an MCP server, step 2).

### Platform and server on one computer, without a domain

For a test on one machine with Docker Desktop (macOS, Windows). Checked on macOS with a server as a second Compose project.

- `MCP_DOMAIN` cannot be `localhost`: the server container would fetch the keys from itself, and nginx refuses a TLS name other
  than `MCP_DOMAIN`. Use `mcp.localhost`; browsers and Node resolve `*.localhost` to the loopback address. A certificate with
  `subjectAltName=DNS:mcp.localhost` from a CA of your own, the CA in `certs/company-ca.crt`.
- `.env`: `MCP_DOMAIN=mcp.localhost`, `MCP_BIND=127.0.0.1`, and on other ports also `MCP_HTTPS_PORT`, `MCP_HTTP_PORT` and
  `MCP_PUBLIC_ORIGIN=https://mcp.localhost:<port>`.
- The server: the CA in its trust store (step 1 above), `MCP_GATEWAY_JWKS_URI=https://mcp.localhost:<port>/.well-known/mcp-jwks.json`,
  and in a `compose.override.yaml` of its `deploy/` directory `extra_hosts: ["mcp.localhost:host-gateway"]` on the server service,
  so that the name leads to the host from inside its container.
- In the portal the address of the server is `https://host.docker.internal:<published port>/mcp`.
- Claude Code: `NODE_EXTRA_CA_CERTS=<the CA file>` and the address `https://mcp.localhost:<port>/mcp`.

On Linux `host.docker.internal` is not defined: the gateway would need `extra_hosts: ["host.docker.internal:host-gateway"]` too.

For `ca` mode with a CA that is neither public nor `certs/company-ca.crt`, set `MCP_SERVER_TRUSTED_CAS_FILE` in `.env` to a PEM file with that
CA and run `docker compose up -d`; the gateway then also trusts it for servers. It is optional: without it, servers with a certificate of a
public CA or the company CA are `ca`, the others pinned. A server keeps working only while the gateway can reach its address: the
gateway has its route out through the `egress` network.

## Foreign MCP servers

A foreign MCP server is one that does not carry the aiwcorpo server library (a vendor's or a third party's server). The administrator adds
it in the portal (Administration, fresh OTP; the gateway API is `POST /admin/v1/foreign-servers`); the gateway never talks to it. It talks to the connector, one process in
front of all foreign servers, which holds the credential of the calling user for the length of a call and sends it to the foreign server.
The gateway pushes each server's settings to the connector, so nothing is configured per server in a file. Without a connector address
the portal refuses to add one (`connector_not_configured`); servers that already exist keep working.

The connector is part of the bundle as an overlay, like `servers.example.yaml`, and not of `compose.yaml`: it holds user credentials, the
installations that have no foreign server run without it, and its image comes with the servers package of the offline packages, not with the
platform package. Add it to `.env`:

```bash
COMPOSE_FILE=compose.yaml:connector.yaml                         # with registry access
COMPOSE_FILE=compose.yaml:compose.offline.yaml:connector.yaml    # offline install
```

Add `:servers.yaml` at the end of either line when you also run the servers of `servers.example.yaml`. Without `compose.offline.yaml` in
an offline install the third-party images are named by digest again and Compose tries to pull them. Load the servers package before
the first start with the connector: the image `mcp-connector` is only in that package.

`connector.yaml` starts `mcp-connector` on the `servers` network (the gateway calls `https://mcp-connector.internal:8443`; the certificate
comes from the internal CA, `init` issues it) and on `connector-egress`, a network of its own that carries no other service: the way
to the foreign servers, which must be reachable from this host. `MCP_CONNECTOR_REFUSED_ADDRESSES` (default: the `edge` network) lists
networks the connector never connects to, in addition to the gateway's own list; add the addresses of the platform's other hosts. A
change of the connector's address or CA bundle shows as `connector_policy_mismatch` on every foreign server until both sides have the same
set: `MCP_SERVER_TRUSTED_CAS_FILE` reaches both.

A connector on another host runs from the `deploy/` directory of its repository (the servers package has it). Set
`MCP_CONNECTOR_URL=https://<host>:8443` in `.env`, with a certificate the gateway trusts (`MCP_SERVER_TRUSTED_CAS_FILE`, or public CAs and
`certs/company-ca.crt`, which the JVM store of the gateway holds), and do not use `connector.yaml`. The connector host reaches
`https://<domain>` for the gateway's keys and opens 8443 to the platform host only.

Exactly one connector runs: its configuration, sessions and one-time token ids live in its memory. After a restart the gateway pushes the
configuration again within a minute.

To check the connector:

- `docker compose ps mcp-connector` shows `healthy` (the health check is an open TCP port 8443 inside the container).
- Reachability from the `servers` network, the one the gateway uses (the gateway image has `bash`, not `curl`):

    ```bash
    docker compose exec gateway bash -c 'exec 3<>/dev/tcp/mcp-connector.internal/8443 && echo connector reachable'
    ```

    The connector's `/actuator/health` answers `{"status":"UP"}` over https (the only path without a token); to call it, use a
    container that has `curl` and is attached to the `servers` network, with `certs/company-ca.crt` as the CA.
- Nothing is pushed until a foreign server exists. Add one in the portal, then read `docker compose logs gateway mcp-connector`. The
  connector logs `event=catalog_built serverId=<id> version=... tools=<n>` (or `event=catalog_build_failed serverId=<id> reason=...`)
  once it has taken the configuration and read the tools of the foreign server. The gateway logs only failures: `the configuration of
  <id> not sent to the connector (POST): ...` when the connector is unreachable or the certificate is not trusted, and `the
  configuration of <id> was answered with <status> by the connector (POST)` when it refuses. No such line after adding a server, and
  `catalog_built` in the connector log, means the push worked.

## Configuration of gateway 3.0.0

Set in `.env` (`platform.env` lists them). The defaults keep the behaviour of gateway 2.x: an upgrade changes nothing until an
administrator changes the security settings in the portal (a fresh OTP, audited).

| Variable | Default | Meaning |
| --- | --- | --- |
| `MCP_DEPLOYMENT_PROFILE` | `enterprise` | `enterprise` or `cloud`; anything else stops the gateway. Leave it. |
| `MCP_ADMIN_MFA_MAX_AGE_CAP` | `300` | Upper bound, 300 to 900 seconds, of the window of a fresh login for administrative operations. 300 is the fixed value of 2.x. |
| `MCP_CONFIRMATION_FLOOR` | not set | Set, it is the lowest confirmation level (`none`, `destructive`, `writes`) an administrator can write. Not set, the starting floor is `writes` and an administrator may lower it. |
| `MCP_CONFIRMATION_DEFAULT` | not set | Starting level of users who chose nothing; `writes` as in 2.x (a code for every UPDATE and DESTRUCTIVE call). |
| `MCP_CONFIRMATION_USER_CHOICE` | not set | `false` forbids the administrator to let users pick their own level. Not set, the choice starts off and the administrator may switch it on. |
| `MCP_DESCRIPTION_AUTO_ACCEPT_ALLOWED` | not set | `false` forbids the automatic approval of a change that touches only `title` or `description`. It starts off either way: a description is read by the model, so check what you allow. |
| `MCP_BROKER_CONTRACTS_VERSION` | `8.0.0` | The contracts version of the broker of this bundle. Empty: autonomous agents get no tool that needs a credential. |
| `MCP_CONNECTOR_URL` | empty (set by `connector.yaml`) | Address of the connector; see Foreign MCP servers. |

To keep the lock of 2.x against an administrator as well, set `MCP_CONFIRMATION_FLOOR=writes`, `MCP_CONFIRMATION_USER_CHOICE=false` and
`MCP_DESCRIPTION_AUTO_ACCEPT_ALLOWED=false`. A wrong value stops the gateway at start and its log names the refused setting. The portal and the broker read none of these.

## External identity provider

Users can sign in with an account of your OpenID Connect (or SAML) identity provider, brokered by the bundled Keycloak. Keycloak itself
calls the provider's token and JWKS endpoints, so it needs a route to them (it is on the `egress` network) and, when the provider's
certificate comes from your company CA, the CA in `certs/company-ca.crt`: `init` writes it for Keycloak next to the other trust stores,
and Keycloak trusts it in addition to the public CAs. After adding or changing `company-ca.crt` run `docker compose up -d`, then the
`docker compose restart keycloak` that `init` prints.

1. At the provider, register a client for Keycloak with the redirect URI `https://<domain>/auth/realms/mcp/broker/<alias>/endpoint`
   (`<alias>` is the alias you give the provider in Keycloak). Note the client id and, for a confidential client, the secret. Release the
   scopes `openid profile email` and these claims: a stable subject (`sub`, never changing for a person), the user name, and the group
   names.
2. In the console of the realm `mcp`, Identity providers, add an OpenID Connect provider with that alias, the provider's discovery
   URL, the client id and secret, PKCE S256 and sync mode `force` (so group changes at the provider reach the next login). Add a
   username mapper from the provider's user name claim (for example `preferred_username` or the UPN).
3. Groups must reach the Keycloak token as `mcp-<system>-read` and so on (see Users and the two authenticators). Add one
   Advanced Claim to Group mapper per group: claim `groups`, the exact group name at the provider, the realm group it becomes. A
   provider group without a mapper never reaches the token.
4. First login: a flow with only "Create User If Unique" creates the user without a review page. A local account with the same
   user name or e-mail is not taken over; that login is refused until you remove or rename the local account.
5. Administration needs a token with `acr=mfa`, and Keycloak does not count the provider's second factor. Create a post login flow
   with a conditional sub-flow ("Condition - Level of Authentication", level 2, max age 0) holding "OTP Form" as required, and set
   it as the provider's Post login flow. Without it a user who signed in through the provider can never approve or change
   anything. With it the first login enrolls an OTP in Keycloak, and every fresh confirmation asks for the provider's sign-in and
   then the Keycloak OTP.
6. Leaving the company: disabling the account at the provider stops new logins, but the user in the realm stays enabled and a
   refresh token keeps working. Disable or remove the user in the realm `mcp` as well.

Checked on 2026-12-11 against a Keycloak 26.8.1 standing in for the company provider (own CA, OpenID Connect); a real ADFS or Entra
ID may name its claims differently.

The Helm chart does not deploy Keycloak; see charts/mcp-platform/README.md.

## Certificates

- nginx: yours (`certs/`). After renewing it run `docker compose up -d` (init copies it) and `docker compose restart nginx`.
- Internal: one CA (10 years) and certificates of 2 years for the gateway, broker, portal, Keycloak and OpenBao. `init`
  makes a certificate again when it expires within 30 days (see the next point on restarting). Replacing the CA itself means deleting
  `pki/` in the `secrets` volume. MCP servers have no certificate from this CA.
- `company-ca.crt` also goes into the JVM trust store of the gateway, broker and portal, and into the broker's outbound trust store,
  so that systems behind the broker with a company certificate (GitLab, Jira...) work. Keycloak gets it as a PEM file, for an external identity provider. The broker accepts client certificates only
  from the internal CA: that store is a separate one.
- `init` replaces certificates and trust stores on a running installation without restarting anything. When it does, it ends with
  `warn  certificates or trust stores changed` and the `docker compose restart` command for the services that still use the old
  ones.

### Certificate with openssl

When mkcert is not available (an offline host) and the company has no CA, make one with `openssl`. The name must be in
`subjectAltName`: `init` rejects a certificate that names the domain only in the subject. Set `D` to `MCP_DOMAIN`; run in the bundle
directory, with `certs/` existing:

```bash
D=mcp.corp.test
openssl req -x509 -newkey rsa:4096 -nodes -days 3650 -subj "/CN=Company CA" -keyout ca.key -out certs/company-ca.crt \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
openssl req -newkey rsa:2048 -nodes -subj "/CN=$D" -keyout certs/tls.key -out tls.csr
printf 'subjectAltName=DNS:%s\nbasicConstraints=CA:FALSE\nextendedKeyUsage=serverAuth\n' "$D" > tls.ext
openssl x509 -req -in tls.csr -CA certs/company-ca.crt -CAkey ca.key -CAcreateserial -days 825 -extfile tls.ext -out certs/tls.crt
openssl x509 -in certs/tls.crt -noout -checkhost "$D"
```

The last command prints `Hostname ... does match certificate`. `certs/company-ca.crt` is the CA for `init`; give the same file to every
client that must trust the platform (browsers, `NODE_EXTRA_CA_CERTS` for Claude Code). Keep `ca.key` out of `certs/` and private. For
an IP address instead of a name use `IP:<address>` in `subjectAltName`.

## Docker networks

The project creates 9 networks (`public`, `edge`, `secrets`, `servers`, `keycloak-stores`, `gateway-stores`, `broker-stores`, `egress` and
Compose's `default`), 10 with `connector.yaml` (`connector-egress`). Docker takes a /16 or /20 from its default pools for each; a host with
many projects can run out (`all predefined address pools have been fully subnetted`). Either widen the pools in
`/etc/docker/daemon.json` (`"default-address-pools": [{"base": "10.200.0.0/16", "size": 24}]`, then restart Docker), or give the
networks that fail explicit subnets in an override file that you add to `COMPOSE_FILE` (`p3-pools.yaml`, at the end):

```yaml
networks:
  servers:
    ipam:
      config:
        - subnet: 10.213.1.0/24
  connector-egress:
    ipam:
      config:
        - subnet: 10.213.2.0/24
```

Pick ranges that nothing else on the host or in your company network uses. A network that exists already keeps its old subnet: run
`docker compose down` first. List the pools in use with `docker network ls` and `docker network inspect`.

## OpenBao after a restart

OpenBao starts sealed. `openbao-unseal` initialises it on the first start (one key share) and unseals it after every start of it, so the
platform comes back by itself after a restart of the host. The unseal key is in the volume `openbao-keys`, mounted by that service only.
The trade-off: whoever can read Docker volumes on the host can unseal OpenBao, so the host is the trust boundary, as it is for the other
generated secrets. To keep the key off the host: back up `openbao-keys`, delete it from the host
(`docker compose stop openbao-unseal && docker volume rm mcp-platform_openbao-keys`) and unseal by hand after each start with
`bao operator unseal` from a shell on the `secrets` network. The broker then fails to start until someone does.

The same service provisions OpenBao (Transit keys, AppRole) with a token of the policy `mcp-provisioner`. That token can create the mounts
`secret` and `transit` and the two Transit keys, read the two policies and the broker's AppRole settings, check or set the broker's
secret_id, and read a Raft snapshot. It writes no policy (not even its own) and changes no AppRole setting: the policies
`mcp-provisioner` and `mcp-credential-broker` and the broker role's settings are written with a root token only, at the first start and by
`openbao-recover`. What it can do beyond that, and what to protect: with a secret_id of the broker's role it can log in as the broker, so
it can do everything the broker policy `mcp-credential-broker` allows (`init/init.sh`, `broker_policy`); the Raft snapshot it reads holds every
secret in encrypted form, and the unseal key is in the same volume, so a reader of `openbao-keys` gets everything. The token is not split
into a snapshot token and a provisioning token.

Provisioning compares the two policies and the role with the ones of the release. When they differ it prints `FAIL ... differs from this
release: docker compose run --rm openbao-recover` and leaves them as they are; the broker keeps working on the old policy.

The root token exists only until the first provisioning has worked with that token, then it is revoked and deleted; the provisioner token
(period 768 h) is renewed at every provisioning, which runs at every start of the service and every 6 hours. An installation made before
this restriction keeps working: its first provisioning after the upgrade rewrites `mcp-provisioner` with the narrowed policy, and from then
on the token cannot change it; in the same step that old token writes the broker policy and role settings of this release, so this
upgrade needs no `openbao-recover` run. Later releases that change the policies do.

The volume `openbao-keys` is root-equivalent: it holds the unseal key and the provisioner token, and `docker compose run --rm
openbao-recover` (below) turns the unseal key into a root token. Whoever can read it (or the Docker volumes of the host) controls OpenBao
and every stored credential. Back it up and restrict it like the `secrets` volume.

### When the provisioner token has expired, and after a release that changes a policy

If OpenBao was down for more than 32 days, the token is not renewed and expires; the same happens if `provisioner-token` is lost. With no
root token left, `openbao-unseal` then logs `FAIL the provisioner token has expired or is lost ...` and does not become healthy. A release
that changes the broker policy or the role needs the same command once (the `FAIL ... differs from this release` line). Run:

```bash
docker compose run --rm openbao-recover
```

(`docker compose run --rm init recover` only prints this command: the `init` image has neither the OpenBao client nor the key volume.)
OpenBao 2.6 and later hand out a root token only through an authenticated endpoint, unless a listener sets
`disable_unauthed_generate_root_endpoints = false`. So the command makes `openbao` restart with a second listener on `127.0.0.1:8300`
inside its own container (reachable by nothing else; `openbao/recovery-listener.hcl`), generates a root token with the unseal key, swaps it
at once for one that expires in 15 minutes, revokes every other root token (also those a killed earlier run left behind), writes the
policies, creates a new provisioner token, revokes the root token, closes the listener (a second restart) and runs the provisioning.
`openbao-unseal` unseals after each restart, so OpenBao is unavailable for a few seconds twice. On a failure the command revokes its
tokens and removes the listener as well; `openbao/run.sh` ignores the flag file after 10 minutes even when the command was killed (a
killed run also blocks the next one for those 10 minutes). The command prints `ok` lines and never the tokens. It also works while the
provisioner token is still valid (it replaces it). It revokes every root token it finds, including one an administrator created by hand.

The broker logs in to OpenBao with a role_id and a secret_id that it reads from its environment. That secret_id does not expire: the broker
uses it again whenever its token ends, so a lifetime would only switch the broker off. Replacing it is a manual operation, not automated here.

## Backup

State is in these volumes (prefix `mcp-platform_`): `secrets`, `openbao-keys`, `openbao-data`, `keycloak-db`, `gateway-db`, `broker-db`
and the three Redis volumes. Back up `secrets` and `openbao-keys` together with the databases: without `secrets` the certificates and
passwords do not match the data.

```bash
for db in gateway-postgres:gateway keycloak-postgres:keycloak broker-postgres:broker; do
  docker compose exec -T "${db%%:*}" pg_dump -U "${db##*:}" "${db##*:}" > "${db##*:}.sql"
done
docker compose exec -e BAO_CACERT=/trust/ca.crt openbao-unseal sh -c \
  'BAO_TOKEN=$(cat /keys/provisioner-token) bao operator raft snapshot save /tmp/openbao.snap && cat /tmp/openbao.snap' > openbao.snap
docker run --rm -v mcp-platform_secrets:/s:ro -v mcp-platform_openbao-keys:/k:ro -v "$PWD":/b alpine tar czf /b/secrets.tgz -C / s k
```

The tarball holds every secret of the platform: keep it where only administrators read it.

## Upgrade

Set `MCP_GATEWAY_VERSION`, `MCP_BROKER_VERSION` and `MCP_PORTAL_VERSION` in `.env` (deploy the broker and the gateway before the portal)
and run `docker compose pull && docker compose up -d`. After unpacking a new package also run
`docker compose up -d --force-recreate openbao-unseal`: it runs `init/init.sh` from a bind mount, and Compose does not see a changed
file, so the old script keeps running until the container is recreated. Generated keys and passwords stay. If the log of `openbao-unseal` shows `FAIL ... differs from this release`, run `docker compose run --rm openbao-recover` once (two short OpenBao restarts); a release that changes the OpenBao policies needs it, an upgrade from before the provisioner restriction does not.
The realm is imported only when it does not exist: later changes of `keycloak/realm-mcp.json` do not reach an existing realm, make them
in the console. Installed before the lockout change: in Realm settings, Security defenses, Brute force detection of the realms `mcp`
and `master`, set Max login failures 20, Wait increment 30 seconds, Max wait 5 minutes, Quick login check milliseconds 0 and Minimum
quick login wait 0 seconds. Installed before 2.1.0: run `docker compose down` once before `up -d`, so that Compose recreates
the network `edge` with the fixed subnet nginx uses (`MCP_EDGE_PREFIX`); data stay. Closed network: copy the images to your registry and set `MCP_REGISTRY` and `MCP_THIRD_PARTY_REGISTRY` in `.env`.
The defaults in `compose.yaml` are a tag and the digest of the image (`2.0.1@sha256:...`), so a release pulls exactly the images it was
checked with. A variable replaces the whole default: `MCP_GATEWAY_VERSION=2.0.1-local` pulls or uses that tag without a digest (the way
to run an image you built yourself), and to stay pinned give the tag with its digest, as in the commented lines of `platform.env`. A copy in your own registry has the digest of the
copy: when it differs from the one in `compose.yaml`, set the variable to the plain tag.
Images loaded with `docker load` (the packages of `mcp-platform-offline`) keep their tag but not the registry digest, so Compose would try
to pull them. `compose.offline.yaml` names the same images by tag only; add `COMPOSE_FILE=compose.yaml:compose.offline.yaml` to `.env`
(separator `;` on Windows). The file also sets `pull_policy: never`, so an image that was not loaded is an error (run the load script of the package) and
never a pull by tag. Integrity in this flow comes from `SHA256SUMS` of the image files, which `load-images` checks before loading.

The defaults of this checkout are the images of the 3.0.0 wave built as `3.0.0-SNAPSHOT` for a test: they exist only on the machine that
built them and in the offline packages, not on `ghcr.io`, and they carry no digest. Compose never pulls them (`pull_policy: never`
in their services, and `scripts/check-image-pins.sh` fails on a SNAPSHOT without it), so a missing image is an error: load the packages first.
The Helm chart stays on the last released, digest-pinned versions and refuses a version without a digest. The release replaces the
SNAPSHOT tags with released versions pinned by digest (`scripts/pin-images.sh`).

## Upgrade from 2.x

From gateway 2.1, broker 2.2, portal 2.2 to the 3.0.0 wave. Do the steps in this order; between them the platform keeps working.

1. Back up (Backup above): at least `gateway-postgres`, `broker-postgres` and the `secrets` volume. The gateway migrates its database
   at the first start and there is no way back but the dump.
2. Put the new bundle in place, set the image versions if you do not take the defaults, and `docker compose pull` (or load the
   packages). Then `docker compose up -d --force-recreate openbao-unseal`, as in Upgrade.
3. Broker and gateway first: `docker compose up -d mcp-credential-broker gateway-init gateway`. The broker has no new setting; its
   migration (`V13`) runs by itself. The gateway runs Flyway migrations `V19` to `V22` at the start: server connection options, foreign
   servers, the security settings and the confirmation levels. They add tables and columns and change no row, so existing servers, approvals
   and policies stay. Watch `docker compose logs gateway` until it is healthy. The new settings (Configuration of gateway 3.0.0) default to
   the behaviour of 2.x.
4. Connector, when you use foreign servers: Foreign MCP servers above. A connector of an earlier version (an adapter, one container per
   foreign server) keeps working until you take its server over: add it again in the portal as a foreign server with `adoptServer`, approve the
   connection, and stop the old container.
5. Portal: `docker compose up -d portal`. Never the portal before the gateway and the broker.
6. MCP servers last (the servers package, or `servers.yaml`): `docker compose up -d` in each deploy directory. A 3.0.0 server needs the
   gateway 3.0.0, which is why it comes last; no server setting changed.

After the upgrade: agents (autonomous clients) are refused at every server until an administrator lists their client in
`allowedAgentClients` of that server's policy data (Administration, Servers), and a tool of a foreign server is approved with a risk
class of its own. Nothing else asks for action.

## After a host restart

Nothing, normally: the services restart by themselves and `openbao-unseal` unseals OpenBao. After `docker compose restart` or a
`down` and `up`, finish with `docker compose up -d`: `restart` restarts the one-shot `gateway-init` at the same time as Keycloak, so it
can report a failure although the platform is fine, and `up -d` runs it again in order. Data survive `down`; `down -v` deletes all of it.

## On Kubernetes

`charts/mcp-platform` is a Helm chart for the gateway (with a HorizontalPodAutoscaler), the broker, the portal and nginx, with PostgreSQL,
Redis, Keycloak and OpenBao that you supply. It is new and unreleased (version 0.1.0); the images are the ones `compose.yaml` pins.
Tested on a single-node kind cluster only, not on OpenShift. See [charts/mcp-platform/README.md](charts/mcp-platform/README.md).

## Known limits

- The gateway and the broker each have their own Redis, as asked. The broker publishes `credential.invalidated` on its Redis and the
  gateway subscribes on its own, so the gateway does not learn of a revoked credential at once; its cache keeps one for at most 60 s.
  Pointing both at one Redis closes the gap.
- The broker's outbound trust store holds the company CA for all of its connections, including Keycloak, OpenBao and the gateway on
  the internal network, not only for the systems behind it. A company certificate for one of those internal names would let whoever
  can also redirect that name inside Docker impersonate it to the broker.
- The broker, the gateway and the MCP servers of `servers.example.yaml` share the network `egress` (the Docker address pool of a host with many
  networks may not have room for a second one).
- The gateway's plain-http port 8080 and Keycloak's and the portal's are reachable on the networks they share with the services that do not
  need them (edge, and servers for the gateway and nginx): only nginx is meant to call them, nothing else is blocked.
- The gateway has no setting for trusted proxies; it builds every address it hands out from `MCP_PUBLIC_URL`, never from `X-Forwarded-*`.
