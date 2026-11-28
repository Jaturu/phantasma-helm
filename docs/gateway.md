# Gateway

phantasma never trusts a request header. It relies on the gateway for two
things: a forward-auth check on every path of the console hostname, and mutual
TLS to phantasma. Every object below is optional, so the chart fits any
gateway. With Envoy Gateway the chart can create all of them.

## Routes

Three routes share the console hostname. Gateway API picks the longest
matching path prefix, so the routes here win over the UniFi chart's `/` route.

| Route | Path | Backend | Check | Values |
|-------|------|---------|-------|--------|
| UniFi chart's route | `/` | UniFi web UI | yes | the UniFi chart, plus `envoyGateway.securityPolicy.extraTargetRefs` |
| `<fullname>` | `/sso/`, and `/login` redirected to `/sso/` | phantasma | yes | `httpRoute` |
| `<fullname>-sign-in` | the forward-auth sign-in path | forward-auth service | none, it is the sign-in flow | `forwardAuth.signInRoute` |

```yaml
httpRoute:
  enabled: true
  parentRefs:
    - { name: my-gateway, namespace: envoy-gateway-system, sectionName: https }
  # hostnames defaults to the host of externalUrl
```

## Forward auth

`forwardAuth.service` names the service that checks requests against your
identity provider, for example an identity provider's outpost, oauth2-proxy,
Authelia or Pomerium. The values below use authentik's outpost as an example
only.

```yaml
forwardAuth:
  service:
    name: ak-outpost-unifi-proxy
    namespace: authentik
    port: 9000
  signInRoute:
    enabled: true
    pathPrefix: /outpost.goauthentik.io/
  referenceGrant:
    enabled: true        # routes and policies here reference a Service in another namespace
```

The ReferenceGrant is created in the forward-auth service's namespace, so the
release needs rights to write there.

## Envoy Gateway SecurityPolicy

```yaml
envoyGateway:
  securityPolicy:
    enabled: true
    path: /outpost.goauthentik.io/auth/envoy   # your service's check endpoint
    extraTargetRefs:
      - { group: gateway.networking.k8s.io, kind: HTTPRoute, name: unifi-unifi-os-server }
```

This creates one SecurityPolicy with `extAuth` over HTTP against
`forwardAuth.service`, passing the `cookie` and `x-forwarded-proto` headers
(`headersToExtAuth`). It always targets the `/sso/` route. Add the UniFi
chart's route in `extraTargetRefs`, since the check must cover every path of
the console hostname, not only `/sso/`. Nothing from the check is passed to the
backends.

Envoy Gateway 1.6 or newer is needed, with the Backend API enabled and Gateway
API `BackendTLSPolicy`.

## Mutual TLS

The gateway presents a client certificate with the DNS name `gatewayCertName`
and verifies phantasma's server certificate.

```yaml
gatewayClientCertificate:
  enabled: true
  namespace: envoy-gateway-system
  secretName: envoy-backend-client
backendTLSPolicy:
  enabled: true
  # apiVersion: gateway.networking.k8s.io/v1alpha3   # if your Gateway API install serves only that
```

The BackendTLSPolicy verifies the server certificate against `tls.backendCa`,
the CA that issued it, and the Service's cluster DNS name. Set it whenever the
policy is on:

```yaml
tls:
  backendCa:
    configMap: private-root-ca
```

`tls.ca` is not used here, because with a public identity provider it holds
public roots. The client certificate goes into the `EnvoyProxy`
config your gateway uses, which the chart does not manage because it is shared
by every app on the gateway:

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
spec:
  backendTLS:
    clientCertificateRef: { kind: Secret, name: envoy-backend-client, namespace: envoy-gateway-system }
```

Changing `EnvoyProxy` restarts the Envoy pods once. Envoy then presents this
certificate to every TLS backend. Other backends ignore it.

## NetworkPolicy

```yaml
networkPolicy:
  enabled: true
  from:
    - namespaceSelector:
        matchLabels: { kubernetes.io/metadata.name: envoy-gateway-system }
```

This allows the TLS port only from the listed peers. Mutual TLS already refuses
everyone else, so this is a second layer. Kubelet probes reach the health port
regardless on most network plugins.

## Other gateways

Leave `httpRoute`, `backendTLSPolicy` and `envoyGateway` off and configure the
gateway by hand. The requirements stay the same:

- Check every path of the console hostname against the forward-auth service,
  and pass only members of the admin groups.
- Route the forward-auth service's own sign-in path to it without a check.
- Route `/sso/` to the Service on port 443 over TLS, presenting a client
  certificate for `gatewayCertName` and verifying the server certificate.

With Traefik use its ForwardAuth middleware and a ServersTransport with the
client certificate. With ingress-nginx use `auth-url` and the
`proxy-ssl-*` annotations.
