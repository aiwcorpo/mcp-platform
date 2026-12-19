# AGENTS.md

mcp-platform is the Docker Compose bundle that runs the whole [MCP Platform](https://github.com/aiwcorpo/mcp-platform) on
one host: nginx, Keycloak, OpenBao, the gateway, the credential broker and the portal, each with its PostgreSQL or Redis.
It holds no application code and no test suite; the components and their contracts live in their own repositories (table
in README). `mcp-platform-offline` packages the images this file names. README is the product page and quick start; the operator manual is [docs/operations.md](docs/operations.md).

## Checks

CI (`.github/workflows/ci.yml`) runs one script, and so should you before a commit:

```bash
scripts/verify.sh
```

It checks the chart (`scripts/check-chart.sh`: copies, image versions, `helm lint` and `helm template` when helm is installed) and renders `compose.yaml` alone and with `servers.example.yaml` (dummy `MCP_DOMAIN` and `MCP_GITLAB_URL`, under its own project
name), checks that rendering without `MCP_DOMAIN` fails on purpose, runs `sh -n`, `bash -n` and shellcheck on every script, and
runs `scripts/check-image-pins.sh`, `scripts/check-offline-images.sh` and `scripts/check-text.sh`. By hand, `docker compose --env-file <file> config -q` prints
nothing on success.

Do not run `docker compose up`, `down`, `restart`, `pull` or `run`: `compose.yaml` fixes the project name to
`mcp-platform`, so from any checkout or worktree these act on the same containers and volumes as a real installation
on this machine. `down -v` deletes all platform data.

## Layout

- `compose.yaml`: every service, network and volume; the anchors at the top (`x-hardened`, `x-java`, `x-store`) carry the
  shared hardening (`cap_drop: [ALL]`, `no-new-privileges`, read-only root for Java). New services use them.
- `init/init.sh`: the single setup entry point. Runs in `init` (checks `certs/`, generates the internal CA, certificates,
  passwords, keys) and as `init.sh openbao` in `openbao-unseal` (initialise, unseal, provision). The OpenBao policies
  `mcp-provisioner` and `mcp-credential-broker` are written here.
- `openbao/server.hcl`, `openbao/run.sh` and `openbao/recovery-listener.hcl` (the server starts through run.sh, which restarts it with the listener while `openbao-recover` runs), `keycloak/realm-mcp.json` (imported only when the realm does not exist yet), `keycloak/configure.sh`
  (one-time `keycloak-config`), `nginx/` (`servers.conf.template` is rendered with envsubst at start), `portal/iga-catalog.yaml`.
- `charts/mcp-platform/`: the Helm chart for Kubernetes (gateway with HPA, broker, portal, nginx; PostgreSQL, Redis, Keycloak and
  OpenBao are the operator's). `files/` holds copies of `nginx/` and `portal/iga-catalog.yaml`, and `values.yaml` the image versions
  of `compose.yaml`; `scripts/check-chart.sh` fails when they drift. A change of a variable in `compose.yaml` for these services
  needs the matching change in the chart's `values.yaml` and templates, and `scripts/pin-images.sh` does not write the chart:
  copy the new `<tag>@<digest>` values by hand.
- `compose.offline.yaml`: the same images by repository and tag without digest, for hosts that load images with `docker load`.
  `scripts/check-offline-images.sh` fails when it names other images than `compose.yaml`; `scripts/pin-images.sh` updates the
  versions in it. A new service or a changed third-party tag needs the matching change there.
- `platform.env`: the committed template users copy to `.env`. `servers.example.yaml`: example MCP server overlay.
- `.env` and `certs/` (except `.gitkeep`) are git-ignored and hold a real installation's domain, certificates and keys.
  Never read, print or commit them.

## Rules

- Every image is pinned by tag and `@sha256:` digest; change both together. The aiwcorpo images use
  `MCP_GATEWAY_VERSION`, `MCP_BROKER_VERSION`, `MCP_PORTAL_VERSION` (and `MCP_GITLAB_VERSION`) whose default is
  `<tag>@<digest>` in `compose.yaml`; keep the commented defaults in `platform.env` equal. Write them with
  `scripts/pin-images.sh`, never by hand; `scripts/check-image-pins.sh` fails on an image without a digest.
  Raise the broker and gateway defaults before or with the portal, never the portal alone.
- `init` must stay idempotent: a second start keeps every generated value and changes nothing. A failed check prints
  `FAIL  <reason>` and stops the start; use the existing `ok`/`new`/`warn`/`fail` helpers for output. Never print a
  generated secret to the log; an operator reads one with
  `docker compose run --rm init show <what>`.
- Only nginx publishes ports; every network except `public` and `egress` is `internal: true`. OpenBao stays on `secrets`,
  reachable by the broker only. The broker's client trust store holds only the internal CA; `company-ca.crt` goes to its
  outbound store and the JVM trust stores.
- Changes to the OpenBao policies (`init/init.sh`) or `openbao/` need a person's review before merge.
- `keycloak/realm-mcp.json` does not reach existing installations; say in `docs/operations.md` how an operator applies a change by hand.
- `docs/operations.md` is the operator manual: update it in the same commit when a variable, a service, a port or a step changes.
  The README quick start too, when the change touches it.

## Boundaries

Do not do any of this without a person's explicit yes: tag, release, push to main, change the default component versions,
start or stop any Compose project on this machine, touch real Keycloak, OpenBao or user accounts. Never commit `.env`,
anything from `certs/`, generated passwords, tokens, keys, internal host names or IP addresses. Examples use
`mcp.corp.test` and dummy values only.

## Pull requests

One change per PR. Commit subject in English, imperative, up to 72 characters; the body says what changed and why (link the
component issue when a default version moves). The checks above must pass. User-visible changes go under `## Unreleased` in
[CHANGELOG.md](CHANGELOG.md); [CONTRIBUTING.md](CONTRIBUTING.md) has the release steps; SECURITY.md says which reports belong here.
