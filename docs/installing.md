# Installing

This follows the [phantasma setup guide](https://github.com/Jaturu/phantasma/blob/main/docs/setup.md), Steps 1 to 8, and names
the chart values for each step. Read that guide for the reasons behind each
step. The examples use these placeholders:

| Placeholder | Meaning |
|-------------|---------|
| `unifi.example.com` | Console hostname |
| `auth.example.com` | Identity provider hostname |
| `gateway.example.com` | DNS name for the gateway's client certificate, used for nothing else |
| `my-ca-issuer` | cert-manager ClusterIssuer backed by your private CA |
| `private-root-ca` | ConfigMap in `unifi` holding that CA as `ca.crt` |
| `my-gateway` | Gateway in `envoy-gateway-system` |

## Before you start

- UniFi OS Server running behind your gateway at `https://unifi.example.com`.
- An OIDC provider that puts group or role names in the ID token, and a
  forward-auth service that can gate the console hostname.
- cert-manager with an issuer for your private CA, or certificates you manage
  yourself.
- A way to keep secrets out of Git in plain text, such as sops.

## 1. UniFi accounts

Automatic accounts are recommended. With them, create only the staff role and
the provisioning account, then follow [Automatic accounts](provisioning.md).
For hand-made accounts, create a local UniFi account per person, as in
[Step 1](https://github.com/Jaturu/phantasma/blob/main/docs/setup.md#step-1-create-a-unifi-account-per-person) of the phantasma guide.

## 2. Identity provider

Create the forward-auth gate and an OIDC client with the authorization code
flow, PKCE and an asymmetric signing key, restricted to the admin groups. The
redirect URI is `https://unifi.example.com/sso/callback`. Then set:

```yaml
oidc:
  issuer: https://auth.example.com/application/o/phantasma/   # must equal the token's iss
  clientId: <client ID>
  clientSecret:
    existingSecret: phantasma-oidc     # key client-secret
  # Only when your provider differs from the defaults:
  # scopes: openid email profile groups
  # groupsClaim: roles
requiredGroup: unifi-admins
```

Provider notes for Keycloak, Microsoft Entra ID, Okta and Google Workspace are
in [Other identity providers and gateways](https://github.com/Jaturu/phantasma/blob/main/docs/setup.md#other-identity-providers-and-gateways).

## 3. Certificates

phantasma needs a server certificate and accepts only a client certificate from
`tls.clientCa` that carries `gatewayCertName`.

With cert-manager:

```yaml
gatewayCertName: gateway.example.com
tls:
  certificate:
    enabled: true
    issuerRef: { kind: ClusterIssuer, name: my-ca-issuer }
  ca:
    configMap: private-root-ca
  clientCa:
    configMap: private-root-ca
gatewayClientCertificate:
  enabled: true
  namespace: envoy-gateway-system      # where the gateway reads it
  secretName: envoy-backend-client
```

The server certificate is issued for the Service's cluster DNS name,
`<release>-phantasma.<namespace>.svc.cluster.local` (or `<release>.<namespace>...`
when the release name contains `phantasma`). Without cert-manager, set
`tls.existingSecret` to a `kubernetes.io/tls` Secret instead.

`tls.ca` is trusted for the identity provider's, the directory's and Vault's
TLS. `tls.clientCa` is trusted only for the gateway's client certificate. With
one private CA for everything, both name the same ConfigMap. With a public
identity provider, `tls.ca` holds public roots, and `tls.clientCa` must hold
only the private CA that issues the gateway certificate. A public CA in
`tls.clientCa` could issue a certificate the listener accepts.

The gateway client Certificate is created in another namespace, so the release
needs rights to write there. Leave it off and create it yourself if it does not.

## 4. Secrets and the account map

Create the Secrets from your encrypted store before installing. The chart only
references them.

| Secret | Keys | Value |
|--------|------|-------|
| `phantasma-oidc` | `client-secret` | `oidc.clientSecret.existingSecret` |
| `phantasma-passwords` | one per UniFi username | `passwords.files.existingSecret` |

The account map can live in the values, since it holds no secrets:

```yaml
accounts:
  map:
    alice@example.com: alice
    bob@example.com: bob
```

The chart renders it into a ConfigMap and restarts the pod when it changes,
because phantasma reads it only at startup. With `accounts.existingConfigMap`
the restart is up to you.

## 5. Deploy

```yaml
externalUrl: https://unifi.example.com
unifi:
  url: https://unifi-unifi-os-server-webui.unifi.svc.cluster.local
  certSha256: <fingerprint>
passwords:
  files:
    existingSecret: phantasma-passwords
```

`unifi.url` is the UniFi chart's web UI Service, `https://` only. Check its
name with `kubectl -n unifi get svc`. `unifi.host` defaults to the host of
`externalUrl`.

phantasma sends passwords to UniFi only if UniFi presents the certificate
pinned in `unifi.certSha256`. Read the fingerprint from a pod that can reach
the Service:

```console
openssl s_client -connect unifi-unifi-os-server-webui.unifi.svc.cluster.local:443 </dev/null 2>/dev/null \
  | openssl x509 -noout -fingerprint -sha256
```

Colons in the output are fine. When UniFi's certificate changes, sign-in fails
until the pin is updated. `unifi.insecureSkipVerify: true` turns the check off
and is for testing only.

```console
helm install phantasma phantasma/phantasma --namespace unifi -f values.yaml
kubectl -n unifi logs deploy/phantasma
```

The pod logs `listening` once it is up. It exits with a clear message if a
setting or file is missing, or if OIDC discovery fails. The chart already
refuses most invalid combinations at render time.

## 6. Gateway

See [gateway.md](gateway.md). With Envoy Gateway the chart can create all of
it except the client certificate in the `EnvoyProxy` config.

## 7. Close the other ways in

Remove port 443 from the UniFi LoadBalancer and turn off UI.com remote access.
The UniFi chart supports a per-port Service type, so the web UI Service can be
`ClusterIP` while device ports (8080, 3478, 10003) stay on the LoadBalancer.

## 8. Verify

Run the checks in [Step 8](https://github.com/Jaturu/phantasma/blob/main/docs/setup.md#step-8-verify) of the phantasma guide. From another pod, a TLS
connection to the Service without the gateway's certificate must be refused
during the handshake.
