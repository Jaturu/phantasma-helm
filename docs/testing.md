# Testing

| Layer | Command | Needs | Checks |
|-------|---------|-------|--------|
| Lint | `make lint` | helm | `helm lint` with the minimal values |
| Template unit tests | `make test-unit` | helm, helm-unittest plugin | Every render-time check, password sources, mounts, env, probes, security contexts, gateway objects |
| Schema validation | `make test-schema` | helm, kubeconform | Rendered manifests are valid Kubernetes, Gateway API, Envoy Gateway and cert-manager objects, across several scenarios |
| File lint | `make lint-files` | shellcheck | Shell scripts |
| Chart README | `make docs-check` | helm-docs | The generated README matches `values.yaml` |
| Source scan | CI only | docker | Trivy secret and misconfiguration scan of the tree, including the rendered chart |

`make test` runs lint, unit and schema. `make test-all` runs everything except
the source scan.

phantasma itself is tested end to end in its own repository, with UniFi OS
Server, an identity provider and Envoy in Docker. This repository tests what
the chart renders.

## Tool setup

```console
helm plugin install https://github.com/helm-unittest/helm-unittest --version v1.0.3 --verify=false
brew install kubeconform helm-docs shellcheck
```

## Template unit tests

Suites live in [`charts/phantasma/tests/`](../charts/phantasma/tests) and are
excluded from the packaged chart by `.helmignore`.

| Suite | Covers |
|-------|--------|
| `validation_test.yaml` | Each render-time check fails with its message, and the valid combinations next to it render |
| `deployment_test.yaml` | Image and digest, env, optional settings left to app defaults, mounts and modes, each password source, directories, notify webhook, checksums, extras |
| `resources_test.yaml` | Service, ServiceAccount, RBAC, ConfigMaps, Certificates, HTTPRoutes, BackendTLSPolicy, ReferenceGrant, SecurityPolicy, NetworkPolicy |

Run one suite with `helm unittest -f 'tests/validation_test.yaml' charts/phantasma`.

When phantasma adds a startup check, add the matching template check and a
test for it, so the chart refuses the setting before a pod crash-loops on it.

## Schema validation

[`tests/schema.sh`](../tests/schema.sh) renders the chart once per file in
[`tests/values/`](../tests/values) and validates the output with
`kubeconform -strict`, using the Kubernetes schemas plus CRD schemas from the
datreeio catalog.

| Scenario | Exercises |
|----------|-----------|
| `default.yaml` | Hand-made accounts, passwords from a Secret |
| `provision-kubernetes.yaml` | Kubernetes password store and RBAC, HTTP directory, owner mode, server Certificate |
| `vault-keycloak.yaml` | Vault password store, Keycloak directory, existing role map, deny mode |
| `full.yaml` | Every optional object: both Certificates, both HTTPRoutes, BackendTLSPolicy, ReferenceGrant, SecurityPolicy, NetworkPolicy, inline role map, notify mode, file directory |

`KUBE_VERSION=1.33.0 tests/schema.sh` pins the schema version.
