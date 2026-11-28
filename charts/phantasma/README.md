# phantasma

![Version: 0.2.0](https://img.shields.io/badge/Version-0.2.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 0.1.0](https://img.shields.io/badge/AppVersion-0.1.0-informational?style=flat-square)

Authentication bridge that gives apps without OpenID Connect support single sign-on through provisioned shadow accounts. Works with UniFi OS Server.

[phantasma](https://github.com/Jaturu/phantasma) is an authentication bridge
that gives apps without OpenID Connect support single sign-on, using
provisioned shadow accounts and credential injection. It works with UniFi OS
Server. It signs people in through your OpenID Connect provider, then logs them
in to their own local UniFi account. This chart deploys it with the settings,
mounts and permissions described in the [phantasma docs](https://github.com/Jaturu/phantasma/blob/main/docs), and can
also create the certificates and gateway objects around it.

Nothing in the chart is tied to one identity provider. The examples use
authentik, which is only one option.

## Features

- All phantasma settings as values. Optional settings are left out unless set,
  so the app's own defaults apply.
- Passwords from a Secret, from the Kubernetes API (with a Role limited to the
  Secrets it uses), or from Vault or OpenBao with a short-lived projected service account token.
- Automatic accounts with any of the supported directories, an optional role
  map and all three Super Admin modes.
- Every secret comes from an existing Secret and is mounted as a file with mode
  0440. The chart never creates or reads secret values.
- Optional cert-manager Certificates for the server and the gateway client.
- Optional Gateway API objects: the `/sso/` HTTPRoute with the `/login`
  redirect, a route for the forward-auth sign-in flow, a BackendTLSPolicy and a
  ReferenceGrant. Optional Envoy Gateway SecurityPolicy for the forward-auth
  check.
- Restricted Pod Security Standard: non-root, read-only root filesystem, all
  capabilities dropped, `RuntimeDefault` seccomp.
- Render-time checks for the setting combinations phantasma refuses at startup.

## Installing

```console
helm repo add phantasma https://jaturu.github.io/phantasma-helm
helm repo update
helm install phantasma phantasma/phantasma --namespace unifi -f values.yaml
```

Or from the OCI registry:

```console
helm install phantasma oci://ghcr.io/jaturu/charts/phantasma --version 0.2.0 \
  --namespace unifi -f values.yaml
```

Create the Secrets first: the OIDC client secret, the passwords (unless they
come from Vault), the server certificate (unless cert-manager issues it) and
the CAs. With automatic accounts and the Kubernetes store, also create the
empty binding Secret. See [Installing](https://github.com/Jaturu/phantasma-helm/blob/main/docs/installing.md).

### Example: hand-made accounts

```yaml
externalUrl: https://unifi.example.com
unifi:
  url: https://unifi-unifi-os-server-webui.unifi.svc.cluster.local
  certSha256: <fingerprint of UniFi's certificate>
oidc:
  issuer: https://auth.example.com/application/o/phantasma/
  clientId: <client ID>
  clientSecret:
    existingSecret: phantasma-oidc
requiredGroup: unifi-admins
gatewayCertName: gateway.example.com
accounts:
  map:
    alice@example.com: alice
passwords:
  files:
    existingSecret: phantasma-passwords
tls:
  certificate:
    enabled: true
    issuerRef: { kind: ClusterIssuer, name: my-ca-issuer }
  ca:
    configMap: private-root-ca
  clientCa:
    configMap: private-root-ca
```

### Example: automatic accounts

```yaml
passwords:
  source: kubernetes
provision:
  enabled: true
  provisionerUsername: provisioner
  role: Network Admin
  directory:
    type: keycloak
    url: https://keycloak.example.com
    realm: main
    clientId: phantasma-directory
    clientSecret:
      existingSecret: phantasma-directory
```

## Guides

| Guide | Covers |
|-------|--------|
| [Installing](https://github.com/Jaturu/phantasma-helm/blob/main/docs/installing.md) | The phantasma setup steps, as chart values |
| [Gateway](https://github.com/Jaturu/phantasma-helm/blob/main/docs/gateway.md) | HTTPRoutes, forward auth, mutual TLS, Envoy Gateway and other gateways |
| [Automatic accounts](https://github.com/Jaturu/phantasma-helm/blob/main/docs/provisioning.md) | Password stores, directories, role maps, Super Admin modes |
| [Architecture](https://github.com/Jaturu/phantasma-helm/blob/main/docs/architecture.md) | What the chart renders, mounts and permissions |
| [Upgrading](https://github.com/Jaturu/phantasma-helm/blob/main/docs/upgrading.md) | Image pinning, chart upgrades, uninstalling |

## Requirements

Kubernetes: `>=1.29.0-0`

## Values

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| accounts.existingConfigMap | string | `""` | Use this ConfigMap instead of `map`. Restart the Deployment after changing it. |
| accounts.key | string | `"accounts.json"` | Key in the ConfigMap. |
| accounts.map | object | `{}` | Email to UniFi username, rendered into a ConfigMap. Pods restart when it changes. |
| affinity | object | `{}` | Affinity. |
| backendTLSPolicy.apiVersion | string | `"gateway.networking.k8s.io/v1"` | API version your Gateway API install serves, for example `gateway.networking.k8s.io/v1alpha3`. |
| backendTLSPolicy.enabled | bool | `false` | Create the BackendTLSPolicy. |
| backendTLSPolicy.hostname | string | `""` | Hostname to verify. Defaults to the Service's cluster DNS name. |
| envoyGateway.securityPolicy.enabled | bool | `false` | Check every request to the `/sso/` route against `forwardAuth.service` (extAuth). |
| envoyGateway.securityPolicy.extraTargetRefs | list | `[]` | More routes to gate with the same policy, such as the UniFi chart's route: `[{ group: gateway.networking.k8s.io, kind: HTTPRoute, name: unifi-unifi-os-server }]`. |
| envoyGateway.securityPolicy.headersToExtAuth | list | `["cookie","x-forwarded-proto"]` | Request headers passed to the check. |
| envoyGateway.securityPolicy.path | string | `""` | Path of the forward-auth check, for example `/outpost.goauthentik.io/auth/envoy`. |
| externalUrl | string | `""` | Required. Public console URL, `https://` only (`EXTERNAL_URL`). The redirect URI is `<externalUrl>/sso/callback`. |
| extraEnv | list | `[]` | Extra environment variables for settings the chart does not cover. |
| extraVolumeMounts | list | `[]` | Extra volume mounts. |
| extraVolumes | list | `[]` | Extra volumes. |
| forwardAuth.referenceGrant.enabled | bool | `false` | Create a ReferenceGrant in the service's namespace so routes and policies here may reference it. The release needs rights to write there. |
| forwardAuth.service.name | string | `""` | Service name of the forward-auth service. |
| forwardAuth.service.namespace | string | `""` | Its namespace. Defaults to the release namespace. |
| forwardAuth.service.port | int | `0` | Its port. |
| forwardAuth.signInRoute.enabled | bool | `false` | Route the service's own sign-in path on the console hostname to it, without a check. |
| forwardAuth.signInRoute.pathPrefix | string | `""` | Path prefix of that sign-in flow, for example `/outpost.goauthentik.io/`. |
| fullnameOverride | string | `""` | Override the full resource name prefix. |
| gatewayCertName | string | `""` | Required. DNS name the gateway's client certificate must carry (`GATEWAY_CERT_NAME`). Use a name that serves no other purpose. |
| gatewayClientCertificate.duration | string | `"720h"` | Certificate lifetime. |
| gatewayClientCertificate.enabled | bool | `false` | Create the Certificate. Its DNS name is `gatewayCertName`. |
| gatewayClientCertificate.issuerRef | object | `{}` | Issuer. Defaults to `tls.certificate.issuerRef`. |
| gatewayClientCertificate.namespace | string | `""` | Namespace of the gateway, where the Secret must live. Defaults to the release namespace. |
| gatewayClientCertificate.renewBefore | string | `"240h"` | Renewal time before expiry. |
| gatewayClientCertificate.secretName | string | `""` | Secret name. Defaults to `<fullname>-gateway-client`. |
| httpRoute.annotations | object | `{}` | HTTPRoute annotations. |
| httpRoute.enabled | bool | `false` | Create the HTTPRoute. |
| httpRoute.hostnames | list | `[]` | Hostnames. Defaults to the host of `externalUrl`. |
| httpRoute.loginRedirect | bool | `true` | Also redirect `/login` to `/sso/`. |
| httpRoute.parentRefs | list | `[]` | Gateways to attach to: `[{ name: my-gateway, namespace: gateway-system, sectionName: https }]`. |
| image.digest | string | `""` | Image digest (`sha256:...`). Takes precedence over `tag`. |
| image.pullPolicy | string | `"IfNotPresent"` | Image pull policy. |
| image.repository | string | `"ghcr.io/jaturu/phantasma"` | phantasma image. |
| image.tag | string | `""` | Image tag. Defaults to the chart's `appVersion`. Use a released version, never a moving tag. |
| imagePullSecrets | list | `[]` | Image pull secrets, for example `[{ name: regcred }]`. |
| nameOverride | string | `""` | Override the chart name in resource names. |
| networkPolicy.enabled | bool | `false` | Allow ingress to the TLS port only from `networkPolicy.from`. |
| networkPolicy.from | list | `[]` | Peers allowed to connect, normally the gateway's pods: `[{ namespaceSelector: { matchLabels: { kubernetes.io/metadata.name: envoy-gateway-system } } }]`. |
| nodeSelector | object | `{}` | Node selector. |
| oidc.clientId | string | `""` | Required. OIDC client ID (`OIDC_CLIENT_ID`). |
| oidc.clientSecret.existingSecret | string | `""` | Required. Secret holding the OIDC client secret. Not created by the chart. |
| oidc.clientSecret.key | string | `"client-secret"` | Key in that Secret. |
| oidc.emailClaim | string | `""` | Claim with the email address (`OIDC_EMAIL_CLAIM`). App default `email`. Any other claim needs `requireVerifiedEmail: false` and is refused with directory `authentik` or `keycloak`. |
| oidc.groupsClaim | string | `""` | Claim with group or role names (`OIDC_GROUPS_CLAIM`). App default `groups`. |
| oidc.issuer | string | `""` | Required. OIDC issuer URL (`OIDC_ISSUER`). Must match the token's `iss` exactly. |
| oidc.nameClaim | string | `""` | Claim with the display name (`OIDC_NAME_CLAIM`). App default `name`. |
| oidc.requireVerifiedEmail | bool | `true` | Refuse sign-in unless the token has `email_verified` true (`OIDC_REQUIRE_VERIFIED_EMAIL`). Set `false` only if the provider does not send the claim and people cannot change their email. |
| oidc.scopes | string | `""` | Scopes, space separated (`OIDC_SCOPES`). App default `openid email profile`. |
| passwords.files.bindingsClaim | string | `""` | Writable PersistentVolumeClaim for identity bindings (`BINDINGS_DIR`). Required with `provision.enabled`. Must not be `existingClaim`. |
| passwords.files.existingClaim | string | `""` | Writable PersistentVolumeClaim instead of a Secret, needed for `files` with provisioning. |
| passwords.files.existingSecret | string | `""` | Secret with one key per UniFi username, mounted read-only. Not created by the chart. |
| passwords.kubernetes.bindingsSecretName | string | `"phantasma-bindings"` | Secret holding which identity owns which account, used with `provision.enabled` (`BINDINGS_SECRET`). Not created by the chart: create it empty before install, and never overwrite or delete it. Must differ from `secretName`. |
| passwords.kubernetes.secretName | string | `"phantasma-passwords"` | Secret read and written through the API (`PASSWORDS_SECRET`). Not created by the chart. Keep it out of automated sync after the first apply, it changes at runtime. |
| passwords.source | string | `"files"` | Where UniFi passwords come from (`PASSWORD_SOURCE`): `files`, `kubernetes` or `vault`. |
| passwords.vault.addr | string | `""` | Vault or OpenBao URL, `https://` only (`VAULT_ADDR`). Trusted through `tls.ca`. |
| passwords.vault.audience | string | `"vault"` | Audience of the projected service account token Vault checks. |
| passwords.vault.authMount | string | `""` | Kubernetes auth mount (`VAULT_AUTH_MOUNT`). App default `kubernetes`. |
| passwords.vault.bindingsPathPrefix | string | `""` | Path under the KV mount for identity bindings, used with `provision.enabled` (`VAULT_BINDINGS_PREFIX`). App default `phantasma-bindings`. Must differ from `pathPrefix`. |
| passwords.vault.kvMount | string | `""` | KV v2 mount (`VAULT_KV_MOUNT`). App default `secret`. |
| passwords.vault.pathPrefix | string | `""` | Path under the KV mount (`VAULT_PATH_PREFIX`). App default `phantasma`. |
| passwords.vault.role | string | `""` | Kubernetes auth role (`VAULT_ROLE`). |
| passwords.vault.tokenExpirationSeconds | int | `600` | Lifetime of the projected token. |
| podAnnotations | object | `{}` | Pod annotations. |
| podLabels | object | `{}` | Extra pod labels. |
| podSecurityContext | object | `{"fsGroup":65532,"runAsGroup":65532,"runAsNonRoot":true,"runAsUser":65532,"seccompProfile":{"type":"RuntimeDefault"}}` | Pod security context. The distroless image runs as user 65532. |
| priorityClassName | string | `""` | Priority class name. |
| provision.allowRebind | bool | `false` | Let an account that lost both its password and its binding go to the first identity that signs in with its email (`PROVISION_ALLOW_REBIND`). Recovery only. |
| provision.directory.clientId | string | `""` | Keycloak service-account client ID (`DIRECTORY_CLIENT_ID`). |
| provision.directory.clientSecret.existingSecret | string | `""` | Secret with the Keycloak client secret (`DIRECTORY_CLIENT_SECRET_FILE`). |
| provision.directory.clientSecret.key | string | `"client-secret"` | Key in that Secret. |
| provision.directory.file.existingConfigMap | string | `""` | ConfigMap with the groups JSON, for `file` (`DIRECTORY_FILE`). |
| provision.directory.file.key | string | `"directory.json"` | Key in the ConfigMap. |
| provision.directory.realm | string | `""` | Keycloak realm (`DIRECTORY_REALM`). |
| provision.directory.token.existingSecret | string | `""` | Secret with the bearer token, required for `authentik`, optional for `http` (`DIRECTORY_TOKEN_FILE`). |
| provision.directory.token.key | string | `"token"` | Key in that Secret. |
| provision.directory.type | string | `"none"` | Where group membership is read for cleanup (`DIRECTORY`): `authentik`, `keycloak`, `http`, `file` or `none`. |
| provision.directory.url | string | `""` | Directory base URL, for `authentik`, `keycloak` and `http` (`DIRECTORY_URL`). |
| provision.enabled | bool | `false` | Create UniFi accounts on first sign-in and remove them when people leave (`PROVISION`). Needs `passwords.source` `kubernetes` or `vault`, or `files` with `existingClaim`. |
| provision.maxRemovals | int | `0` | Most accounts one reconcile run may remove (`RECONCILE_MAX_REMOVALS`). `0` leaves the app default `100`. |
| provision.prefix | string | `""` | Username prefix of managed accounts (`PROVISION_PREFIX`), 3 to 20 characters. App default `sso-`. |
| provision.provisionerPasswordKey | string | `""` | Key in the password store for the provisioner (`PROVISIONER_PASSWORD_KEY`). App default the provisioner username. |
| provision.provisionerUsername | string | `""` | Required with provisioning. Local UniFi Super Admin that manages accounts (`PROVISIONER_USERNAME`). |
| provision.reconcileInterval | string | `""` | How often departed people are removed (`RECONCILE_INTERVAL`). App default `5m`. |
| provision.role | string | `""` | UniFi role for members of `requiredGroup` without a role map (`PROVISION_ROLE`). App default `Network Admin`. It must already exist in UniFi. |
| provision.roleMap.existingConfigMap | string | `""` | Use this ConfigMap instead of `rules`. |
| provision.roleMap.key | string | `"role-map.json"` | Key in the ConfigMap. |
| provision.roleMap.rules | list | `[]` | Rules mapping groups to UniFi roles and groups (`ROLE_MAP_FILE`), first match wins: `[{ group: unifi-admins, role: Network Admin, unifiGroups: [Network Team] }]`. |
| provision.superAdmin.mode | string | `""` | Changes only the UniFi owner may make (`SUPER_ADMIN_MODE`): `owner`, `notify` or `deny`. App default `owner` with `ownerUsername`, otherwise `deny`. |
| provision.superAdmin.notifyWebhook.existingSecret | string | `""` | Secret holding the webhook URL for `notify` mode (`NOTIFY_WEBHOOK_URL`). Optional. |
| provision.superAdmin.notifyWebhook.key | string | `"url"` | Key in that Secret. |
| provision.superAdmin.ownerPasswordKey | string | `""` | Key in the password store for the owner (`OWNER_PASSWORD_KEY`). |
| provision.superAdmin.ownerUsername | string | `""` | UniFi owner account, for `owner` mode (`OWNER_USERNAME`). |
| rbac.create | bool | `true` | With `passwords.source: kubernetes`, create a Role allowing `get` and `patch` on the password Secret, and with `provision.enabled` the binding Secret, and nothing else. |
| replicaCount | int | `1` | Number of pods. Sign-in state lives in a browser cookie, so more than one works without provisioning. Must be 1 with `provision.enabled` or a writable password volume. |
| requiredGroup | string | `""` | Group that must be in the groups claim (`REQUIRED_GROUP`). Optional when `provision.roleMap` is set. |
| resources | object | `{"limits":{"memory":"64Mi"},"requests":{"cpu":"10m","memory":"16Mi"}}` | Resources. |
| securityContext | object | `{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]},"readOnlyRootFilesystem":true}` | Container security context. |
| service.annotations | object | `{}` | Service annotations. |
| service.port | int | `443` | Service port, named `https`. |
| service.type | string | `"ClusterIP"` | Service type. Keep `ClusterIP`, only the gateway should reach phantasma. |
| serviceAccount.annotations | object | `{}` | ServiceAccount annotations. |
| serviceAccount.create | bool | `true` | Create a ServiceAccount. |
| serviceAccount.name | string | `""` | Name. Defaults to the full name, or `default` when not created. |
| tls.backendCa.configMap | string | `""` | ConfigMap with the CA that issued phantasma's server certificate, for the gateway's check in the BackendTLSPolicy. Required with `backendTLSPolicy.enabled`. Set this or `secret`. |
| tls.backendCa.secret | string | `""` | Secret with the CA instead of a ConfigMap. Key `ca.crt`, as Gateway API expects. |
| tls.ca.configMap | string | `""` | ConfigMap with the CA for the provider's, the directory's and Vault's TLS (`ROOT_CA_FILE`). Set this or `secret`. |
| tls.ca.key | string | `"ca.crt"` | Key holding the CA certificate. |
| tls.ca.secret | string | `""` | Secret with the CA instead of a ConfigMap. |
| tls.certificate.dnsNames | list | `[]` | DNS names. Defaults to the Service's cluster DNS name. |
| tls.certificate.duration | string | `"720h"` | Certificate lifetime. |
| tls.certificate.enabled | bool | `false` | Create a cert-manager Certificate for the server certificate. |
| tls.certificate.issuerRef | object | `{"kind":"ClusterIssuer","name":""}` | cert-manager issuer backed by your private CA. |
| tls.certificate.renewBefore | string | `"240h"` | Renewal time before expiry. phantasma reloads the files, no restart needed. |
| tls.clientCa.configMap | string | `""` | ConfigMap with the CA that issues the gateway's client certificate (`CLIENT_CA_FILE`). Set this or `secret`. May be the same as `tls.ca` when one private CA signs everything. Keep public CAs out of it. |
| tls.clientCa.key | string | `"ca.crt"` | Key holding the CA certificate. |
| tls.clientCa.secret | string | `""` | Secret with the CA instead of a ConfigMap. |
| tls.existingSecret | string | `""` | Secret of type `kubernetes.io/tls` with the server certificate. Required unless `tls.certificate.enabled`. |
| tolerations | list | `[]` | Tolerations. |
| unifi.certSha256 | string | `""` | SHA-256 fingerprint of the certificate UniFi serves, 64 hex characters, colons allowed (`UNIFI_CERT_SHA256`). Required unless `insecureSkipVerify`. Update it when UniFi's certificate changes. |
| unifi.host | string | `""` | Host header sent to UniFi (`UNIFI_HOST`). Defaults to the host of `externalUrl`. |
| unifi.insecureSkipVerify | bool | `false` | Skip the check of UniFi's certificate (`UNIFI_INSECURE_SKIP_VERIFY`). Whoever answers at `url` then receives the stored passwords. For testing only. |
| unifi.url | string | `""` | Required. UniFi web UI as reachable from phantasma, for example the UniFi chart's web UI Service (`UNIFI_URL`). |

## Trademarks

UniFi is a trademark of Ubiquiti Inc. This project is not affiliated with or
endorsed by Ubiquiti.

----------------------------------------------
Autogenerated from chart metadata using [helm-docs v1.14.2](https://github.com/norwoodj/helm-docs/releases/v1.14.2)
