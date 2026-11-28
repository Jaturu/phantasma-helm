# Architecture

## What renders

| Object | When |
|--------|------|
| Deployment, Service, ServiceAccount | Always (ServiceAccount unless `serviceAccount.create: false`) |
| ConfigMap `<fullname>-accounts` | `accounts.map` set |
| ConfigMap `<fullname>-role-map` | `provision.roleMap.rules` set |
| Role and RoleBinding | `passwords.source: kubernetes` and `rbac.create` |
| Certificate `<fullname>-tls` | `tls.certificate.enabled` |
| Certificate `<fullname>-gateway-client` | `gatewayClientCertificate.enabled`, in its `namespace` |
| HTTPRoute `<fullname>` | `httpRoute.enabled` |
| HTTPRoute `<fullname>-sign-in` | `forwardAuth.signInRoute.enabled` |
| BackendTLSPolicy | `backendTLSPolicy.enabled` |
| ReferenceGrant | `forwardAuth.referenceGrant.enabled`, in the forward-auth namespace |
| SecurityPolicy `<fullname>-gate` | `envoyGateway.securityPolicy.enabled` |
| NetworkPolicy | `networkPolicy.enabled` |

The chart never creates a Secret and never reads one.

## Pod

One container, `ghcr.io/jaturu/phantasma`, distroless, user 65532.

| Port | Name | Purpose |
|------|------|---------|
| 8443 | `https` | TLS listener. Requires a client certificate from the CA carrying `gatewayCertName`. The Service exposes it on `service.port` (443) |
| 8081 | `health` | Plain HTTP. Readiness and liveness probes. Not on the Service |

Security context: `runAsNonRoot`, user and group 65532, `fsGroup: 65532`,
`RuntimeDefault` seccomp, no privilege escalation, read-only root filesystem,
all capabilities dropped. This meets the `restricted` Pod Security Standard.

## Mounts

Every file comes from a Secret or ConfigMap. Secret volumes use mode 0440,
readable by the owner and the pod group only. Kubernetes keeps Secret volumes
in memory.

| Path | Source | Setting |
|------|--------|---------|
| `/etc/phantasma/oidc/client-secret` | `oidc.clientSecret` | `OIDC_CLIENT_SECRET_FILE` |
| `/etc/phantasma/ca/ca.crt` | `tls.ca` | `ROOT_CA_FILE` |
| `/etc/phantasma/client-ca/ca.crt` | `tls.clientCa` | `CLIENT_CA_FILE` |
| `/etc/phantasma/tls/tls.crt`, `tls.key` | `tls` | `TLS_CERT_FILE`, `TLS_KEY_FILE` |
| `/etc/phantasma/accounts/accounts.json` | `accounts` | `ACCOUNTS_FILE` |
| `/etc/phantasma/passwords/` | `passwords.files` | `PASSWORDS_DIR` |
| `/etc/phantasma/bindings/` | `passwords.files.bindingsClaim` | `BINDINGS_DIR` |
| `/var/run/secrets/vault/token` | projected token | `VAULT_JWT_FILE` |
| `/etc/phantasma/role-map/role-map.json` | `provision.roleMap` | `ROLE_MAP_FILE` |
| `/etc/phantasma/directory/token` or `client-secret` | `provision.directory` | `DIRECTORY_TOKEN_FILE`, `DIRECTORY_CLIENT_SECRET_FILE` |
| `/etc/phantasma/directory-file/directory.json` | `provision.directory.file` | `DIRECTORY_FILE` |

The only secret passed as an environment variable is the notify webhook URL,
because phantasma reads it from `NOTIFY_WEBHOOK_URL`. It comes from a Secret
through `secretKeyRef`.

## Service account token

The pod mounts the API token only with `passwords.source: kubernetes`, which
needs it to read and patch the passwords Secret. Otherwise
`automountServiceAccountToken` is false on both the ServiceAccount and the pod.
With Vault, a projected token with its own audience and a 10 minute lifetime is
mounted instead, and Vault is the only service that accepts it.

## Restarts

phantasma reads the account map and role map only at startup. When either comes
from the values, a checksum annotation on the pod template restarts the pod on
change. Password files, the server certificate and the CA are read again
without a restart.

## Replicas

The sign-in flow keeps its state in a browser cookie, so several replicas work
for sign-in alone. With provisioning, or passwords on a writable volume, the
chart requires one replica and uses the `Recreate` strategy, so cleanup and
account creation never run in two pods at once.
