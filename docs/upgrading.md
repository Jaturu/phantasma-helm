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
provisioning, the passwords Secret holds the managed accounts' passwords. Keep
it if you may reinstall, or delete it together with the `sso-` accounts in
UniFi. phantasma resets any managed account whose password is missing.
