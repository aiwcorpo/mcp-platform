# MCP Platform: self-hosted MCP gateway and portal for companies

[![Release](https://img.shields.io/github/v/release/aiwcorpo/mcp-platform)](https://github.com/aiwcorpo/mcp-platform/releases)
[![License: Apache-2.0](https://img.shields.io/github/license/aiwcorpo/mcp-platform)](LICENSE)
[![CI](https://github.com/aiwcorpo/mcp-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/aiwcorpo/mcp-platform/actions/workflows/ci.yml)
[![Docs](https://img.shields.io/badge/docs-mcp.aiwcorpo.pl-blue)](https://mcp.aiwcorpo.pl/)

**One MCP address for the whole company.** Claude Code and other MCP clients connect to `https://<your-domain>/mcp`. Every user
signs in with their own account, every call reaches Jira, Confluence, GitLab or any other system with that user's own credentials,
and an administrator decides which tools exist, who may call them, and sees every call in the audit log.

Free and open source (Apache-2.0), runs on your own server with Docker Compose or Kubernetes. Built by
[CorpoAgents](https://corpoagents.com/en/products/mcp-platform).

![The portal: the servers of one user, the sign-in each needs, its tools with the groups that may call them](docs/portal-servers.png)

## Why

Giving AI agents access to company systems usually ends in one of two ways: a shared service token with too many rights inside every
developer's MCP config, or no access at all. MCP Platform sits in between:

- **Per-user credentials.** Each user connects their own token or OAuth account once in the portal. The gateway calls the system as
  that user, so the system's own permissions still apply. Tokens are kept in OpenBao, never in client configs.
- **Approved tools only.** A new MCP server and every change of a tool definition waits for an administrator. Changed tools are hidden
  until approved, which closes the "tool poisoning" and "rug pull" class of attacks.
- **Policies.** Cedar policies decide which groups may call which tools.
- **Human in the loop.** Destructive tools wait for a code from the user's authenticator app.
- **Kill switch and audit.** Stop a server or a single tool at once; every call is in the audit log.

## Use cases

- A development team uses Claude Code with Jira, Confluence and GitLab, each developer with their own rights, without tokens in
  `~/.claude.json`.
- A security team wants one place to approve, limit and log what AI agents do in company systems.
- A company runs its own or third-party MCP servers and wants them behind one sign-in with MFA.

## How it works

```mermaid
flowchart LR
    C["Claude Code / any MCP client"] -->|"OAuth 2.1, /mcp"| N[nginx]
    N --> G[MCP gateway]
    N --> P[Portal]
    N --> K[Keycloak]
    G -->|"policies, approvals, audit"| G
    G -->|"user's credential"| B[Credential broker]
    B --> O[(OpenBao)]
    G --> S1[MCP server: Jira]
    G --> S2[MCP server: GitLab]
    G --> S3[Your MCP server]
    S1 --> J[Jira]
    S2 --> GL[GitLab]
```

The client signs in through Keycloak (password and OTP). The gateway checks the token, the Cedar policies and the approval of the tool,
asks the credential broker for that user's credential for the target system, and forwards the call to the MCP server. The portal is
where users connect their accounts and administrators approve servers, tools and policies.

## Quick start

About 15 minutes on your own computer, no domain needed. The platform runs at `https://mcp.localhost` with a certificate your browser
and Claude Code trust.

**You need:** Docker Desktop (macOS, Windows) or Docker Engine 26+ with Compose 2.23+ (Linux), 8 GiB of memory for Docker, free ports
443, 80 and 33418, [mkcert](https://github.com/FiloSottile/mkcert), [Claude Code](https://docs.claude.com/en/docs/claude-code) and an
authenticator app (Google Authenticator, Microsoft Authenticator, 1Password, ...).

> The images are built for linux/amd64. On Apple Silicon Docker Desktop runs them under emulation: it works, but the first start is slower.

1. Get the bundle and install mkcert (`brew install mkcert` on macOS, `winget install FiloSottile.mkcert` on Windows, your package
   manager on Linux):

    ```bash
    git clone https://github.com/aiwcorpo/mcp-platform.git
    cd mcp-platform
    mkcert -install
    ```

2. Make the certificate and the settings (PowerShell: use `\` in paths and `Copy-Item` instead of `cp`):

    ```bash
    mkcert -cert-file certs/tls.crt -key-file certs/tls.key mcp.localhost
    cp "$(mkcert -CAROOT)/rootCA.pem" certs/company-ca.crt
    cp platform.env .env
    ```

    In `.env` set:

    ```text
    MCP_DOMAIN=mcp.localhost
    MCP_BIND=127.0.0.1
    ```

    Port 443 or 80 taken? Also set `MCP_HTTPS_PORT=8443`, `MCP_HTTP_PORT=8080` and `MCP_PUBLIC_ORIGIN=https://mcp.localhost:8443`.

3. Start and wait until `docker compose ps` shows every service healthy (a few minutes on the first start):

    ```bash
    docker compose up -d
    ```

    If it stops, `docker compose logs init` names the reason (a missing file in `certs/`, a wrong certificate name).

4. Sign in. Read the initial password, open `https://mcp.localhost/`, sign in as `mcp-admin`, set a new password and an OTP:

    ```bash
    docker compose run --rm init show admin-password
    ```

5. Connect Claude Code. Node does not read the system trust store, so point it at the mkcert CA first, then add the server and sign in
   with `/mcp` inside `claude`:

    ```bash
    export NODE_EXTRA_CA_CERTS="$(mkcert -CAROOT)/rootCA.pem"
    claude mcp add --transport http --client-id claude-code --callback-port 33418 platform "https://mcp.localhost/mcp"
    ```

    The portal page "MCP address" shows the same command for your installation.

6. Add your first MCP server. The platform starts empty: add the GitLab server from `servers.example.yaml`, or any MCP server of your
   own, as described in [Add an MCP server](docs/operations.md#add-an-mcp-server). After you approve it in the portal, its tools show up
   in Claude Code.

To remove everything: `docker compose down -v` (containers and all data) and `mkcert -uninstall`.

## MCP endpoint

| | |
| --- | --- |
| Address | `https://<your-domain>/mcp` |
| Transport | Streamable HTTP |
| Protocol versions | `2025-03-26`, `2025-06-18`, `2025-11-25`, `2026-07-28` |
| Authorization | OAuth 2.1 with PKCE through Keycloak; discovery at `/.well-known/oauth-protected-resource` |
| Clients | Claude Code, and any MCP client that supports remote servers with OAuth |

## Production

- **One Docker host:** Linux, a DNS name and a certificate from your company or a public CA. Every internal certificate, password and
  key is generated on the first start. Steps: [docs/operations.md](docs/operations.md#on-one-docker-host).
- **Kubernetes:** Helm chart in [charts/mcp-platform](charts/mcp-platform/README.md) (new, version 0.1.0).
- **No internet access:** image packages in [mcp-platform-offline](https://github.com/aiwcorpo/mcp-platform-offline).

The [operator manual](docs/operations.md) covers users and MFA, adding and removing MCP servers (on the platform host or on another
host), certificates, OpenBao, backup, upgrade and known limits. Full documentation: [mcp.aiwcorpo.pl](https://mcp.aiwcorpo.pl/).

## Components

This repository is the platform: the Compose bundle and Helm chart that run all of it. Each component has its own repository.

| Repository | What |
| --- | --- |
| [mcp-gateway](https://github.com/aiwcorpo/mcp-gateway) | the MCP endpoint: OAuth, policies, approvals, audit |
| [mcp-credential-broker](https://github.com/aiwcorpo/mcp-credential-broker) | per-user connections to the systems behind the gateway |
| [mcp-portal](https://github.com/aiwcorpo/mcp-portal) | self-service portal for users and administrators |
| [mcp-contracts](https://github.com/aiwcorpo/mcp-contracts) | OpenAPI, JSON Schema, Cedar schema and test vectors shared by the components |
| [mcp-server-jira](https://github.com/aiwcorpo/mcp-server-jira), [-confluence](https://github.com/aiwcorpo/mcp-server-confluence), [-gitlab](https://github.com/aiwcorpo/mcp-server-gitlab), [-opensearch](https://github.com/aiwcorpo/mcp-server-opensearch), [-servicedesk](https://github.com/aiwcorpo/mcp-server-servicedesk) | MCP servers for those systems |
| [mcp-server-template](https://github.com/aiwcorpo/mcp-server-template), [mcp-starter-lib](https://github.com/aiwcorpo/mcp-starter-lib) | a new MCP server of your own |
| [mcp-connector](https://github.com/aiwcorpo/mcp-connector) | a third-party MCP server behind the gateway |
| [mcp-platform-offline](https://github.com/aiwcorpo/mcp-platform-offline) | image packages for hosts without internet access |

| Platform | Gateway | Credential broker | Portal |
| --- | --- | --- | --- |
| 2.2.0 | 2.1.0 | 2.2.0 | 2.2.0 |

## Security

Report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md). The design and its trade-offs (MFA, OpenBao unsealing,
network layout, known limits) are documented in the [operator manual](docs/operations.md).

## Contributing and community

Questions and ideas: [issues](https://github.com/aiwcorpo/mcp-platform/issues). Pull requests are welcome, see
[CONTRIBUTING.md](CONTRIBUTING.md). Changes: [CHANGELOG.md](CHANGELOG.md). If MCP Platform is useful to you, a star helps others find it.

## License

Apache-2.0, see [LICENSE](LICENSE).
