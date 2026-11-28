# Upgrading

## The image

The chart's default image tag is its `appVersion`, a released phantasma
version. Pin a digest for a stricter guarantee:

```yaml
image:
  digest: sha256:...
```

Never use a moving tag such as `main` or a `major.minor` tag. An unreviewed
image would arrive on the next pod restart.

Before moving to a new UniFi OS Server release, test it on a disposable
instance with the phantasma live tests. phantasma relies on UniFi's internal
APIs, which can change between releases.

## The chart

```console
helm repo update
helm upgrade phantasma phantasma/phantasma --namespace unifi -f values.yaml
```

### From 0.1.0

Chart 0.2.0 needs new values before the upgrade, or the render
fails:

- `unifi.certSha256`, the fingerprint of UniFi's certificate (see
  [installing.md](installing.md#5-deploy)).
- `tls.clientCa`, the CA that issues the gateway's client certificate. With one
  private CA, set it to the same ConfigMap or Secret as `tls.ca`.
- With `backendTLSPolicy.enabled`, `tls.backendCa`, the CA that issued
  phantasma's server certificate. The policy no longer uses `tls.ca`.
- With provisioning, a binding store (see
  [provisioning.md](provisioning.md#binding-store)). With `kubernetes`, create
  the empty binding Secret before upgrading.

Earlier versions kept bindings in the password store as `<username>.sub`.
phantasma moves each one to the binding store the first time its account is
used, with no manual step. New managed usernames carry 16 hex characters
instead of 6. Existing accounts keep their names.

Vault, the Kubernetes API and the directory are no longer followed through
redirects, so `passwords.vault.addr` must answer directly. Email addresses with
non-ASCII characters are refused at sign-in.

Run `helm template` first and compare. A change to `accounts.map` or
`provision.roleMap.rules` restarts the pod, which is expected. Every UniFi
session survives a phantasma restart, since sessions belong to UniFi.

## Verifying a release

The release workflow signs the OCI chart keyless with cosign. Verify a release
with:

```console
cosign verify ghcr.io/jaturu/charts/phantasma:<version> \
  --certificate-identity-regexp 'https://github.com/Jaturu/phantasma-helm/\.github/workflows/.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Uninstalling

```console
helm uninstall phantasma -n unifi
```

The Secrets you created stay. With `passwords.source: kubernetes` and
provisioning, the passwords Secret holds the managed accounts' passwords and
the binding Secret records who owns each one. Keep both if you may reinstall,
or delete them together with the `sso-` accounts in UniFi. The phantasma
automatic accounts guide covers recovery when either is lost.
