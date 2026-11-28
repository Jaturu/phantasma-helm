# Automatic accounts

With `provision.enabled`, phantasma creates a UniFi account on a person's first
sign-in and removes it after they leave the mapped groups. This is the recommended way to manage accounts. The phantasma
[Automatic accounts](https://github.com/Jaturu/phantasma/blob/main/docs/automatic-accounts.md)
page explains the behavior and the risks of each
choice. This page covers the chart values.

```yaml
provision:
  enabled: true
  provisionerUsername: provisioner      # local Super Admin, no sso- prefix
  role: Network Admin                   # without a role map
```

The chart runs one pod with the `Recreate` strategy, since account creation
and cleanup must not run twice at once. It refuses `replicaCount` above 1.

## Password store

Provisioning writes passwords, so the store must be writable. A Secret volume
is read-only, and the chart refuses `passwords.files.existingSecret` with
provisioning.

| `passwords.source` | What the chart adds |
|--------------------|---------------------|
| `kubernetes` | Turns on the service account token. Creates a Role and RoleBinding with only `get` and `patch` on `passwords.kubernetes.secretName`, by name (`rbac.create`) |
| `vault` | A projected service account token with audience `passwords.vault.audience` at `/var/run/secrets/vault/token`. The token is not otherwise mounted |
| `files` | Only with `passwords.files.existingClaim`, a writable PersistentVolumeClaim |

With `kubernetes`, create the Secret yourself with only the provisioner's
password, and keep it out of automated sync after the first apply. phantasma
adds the managed accounts' passwords to it at runtime, so reapplying the
original file would delete them.

## Directory

`provision.directory.type` says where group membership is read for cleanup.

| Type | Values |
|------|--------|
| `authentik` | `url`, `token.existingSecret` |
| `keycloak` | `url` (without `/realms`), `realm`, `clientId`, `clientSecret.existingSecret` |
| `http` | `url`, optional `token.existingSecret` |
| `file` | `file.existingConfigMap`, a ConfigMap with `{"groups": {"unifi-admins": ["a@example.com"]}}` |
| `none` | Nothing. Accounts of people who leave are never removed |

Each credential is mounted as a file from its Secret with mode 0440.

## Role map

To give different groups different UniFi roles, list rules instead of
`provision.role`. The first matching group wins, so put the most powerful rule
first.

```yaml
provision:
  roleMap:
    rules:
      - { group: unifi-superadmins, role: Super Admin, fallbackRole: Network Admin }
      - { group: unifi-admins, role: Network Admin, unifiGroups: [Network Team] }
      - { group: unifi-viewers, role: Network Viewer, unifiGroups: [Read Only] }
```

With a role map, `requiredGroup` is optional. The chart renders the rules into
a ConfigMap and restarts the pod when they change. `provision.roleMap.existingConfigMap`
points at your own ConfigMap instead.

## Super Admins

| `provision.superAdmin.mode` | Values |
|-----------------------------|--------|
| `owner` | `ownerUsername`, and the owner's password in the store under `ownerPasswordKey` (default the username) |
| `notify` | No `ownerUsername`. Every Super Admin rule needs `fallbackRole`. Optional `notifyWebhook.existingSecret`, a Secret holding the webhook URL |
| `deny` | No `ownerUsername` |

Left empty, phantasma picks `owner` when `ownerUsername` is set and `deny`
otherwise.

## What the chart refuses

The chart fails the render for these combinations, which phantasma would refuse
at startup or which cannot work in a pod:

- Provisioning with passwords from a read-only Secret
- More than one replica with provisioning or a writable password volume
- No `provisionerUsername`
- `requiredGroup` empty without a role map
- A role map without provisioning, or both `rules` and `existingConfigMap`
- A rule without `group` or `role`
- `mode: owner` without `ownerUsername`, or `ownerUsername` with `notify` or `deny`
- A Super Admin rule without `fallbackRole` in `notify` mode
- A `prefix` with characters other than letters, digits, `.`, `_` and `-`
- A provisioner or owner name that starts with the managed-account prefix
- An unknown directory type, or one missing its URL, token, realm, client or ConfigMap
- A directory URL that is not http or https

`reconcileInterval` must be at least `1m`. phantasma checks that at startup.
