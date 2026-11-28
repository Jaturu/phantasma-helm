{{/* ===================================================================
     Names and labels
     =================================================================== */}}

{{- define "phantasma.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "phantasma.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "phantasma.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "phantasma.labels" -}}
helm.sh/chart: {{ include "phantasma.chart" . }}
{{ include "phantasma.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "phantasma.selectorLabels" -}}
app.kubernetes.io/name: {{ include "phantasma.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "phantasma.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "phantasma.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end }}

{{- define "phantasma.imageRef" -}}
{{- if .Values.image.digest -}}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) -}}
{{- end -}}
{{- end }}

{{/* ===================================================================
     Derived values
     =================================================================== */}}

{{- define "phantasma.serviceDNS" -}}
{{- printf "%s.%s.svc.cluster.local" (include "phantasma.fullname" .) .Release.Namespace -}}
{{- end }}

{{- define "phantasma.externalHost" -}}
{{- (urlParse .Values.externalUrl).host -}}
{{- end }}

{{- define "phantasma.tlsSecretName" -}}
{{- if .Values.tls.certificate.enabled -}}
{{- printf "%s-tls" (include "phantasma.fullname" .) -}}
{{- else -}}
{{- .Values.tls.existingSecret -}}
{{- end -}}
{{- end }}

{{- define "phantasma.gatewayClientSecretName" -}}
{{- default (printf "%s-gateway-client" (include "phantasma.fullname" .)) .Values.gatewayClientCertificate.secretName -}}
{{- end }}

{{- define "phantasma.forwardAuthNamespace" -}}
{{- default .Release.Namespace .Values.forwardAuth.service.namespace -}}
{{- end }}

{{/* Accounts file: true when one is mounted */}}
{{- define "phantasma.hasAccounts" -}}
{{- if or .Values.accounts.map .Values.accounts.existingConfigMap }}true{{ end -}}
{{- end }}

{{- define "phantasma.accountsConfigMap" -}}
{{- default (printf "%s-accounts" (include "phantasma.fullname" .)) .Values.accounts.existingConfigMap -}}
{{- end }}

{{- define "phantasma.hasRoleMap" -}}
{{- if and .Values.provision.enabled (or .Values.provision.roleMap.rules .Values.provision.roleMap.existingConfigMap) }}true{{ end -}}
{{- end }}

{{- define "phantasma.roleMapConfigMap" -}}
{{- default (printf "%s-role-map" (include "phantasma.fullname" .)) .Values.provision.roleMap.existingConfigMap -}}
{{- end }}

{{/* ===================================================================
     Validation: the combinations phantasma rejects at startup, and the
     chart's own requirements. Fails the render with a clear message.
     =================================================================== */}}

{{- define "phantasma.validate" -}}
{{- $v := .Values -}}
{{- range $k := list "externalUrl" "gatewayCertName" -}}
{{- if not (index $v $k) -}}
{{- fail (printf "%s is required" $k) -}}
{{- end -}}
{{- end -}}
{{- if not (hasPrefix "https://" $v.externalUrl) -}}
{{- fail "externalUrl must start with https://" -}}
{{- end -}}
{{- if not $v.unifi.url -}}{{- fail "unifi.url is required" -}}{{- end -}}
{{- if not (hasPrefix "https://" $v.unifi.url) -}}{{- fail "unifi.url must start with https://" -}}{{- end -}}
{{- if and $v.unifi.certSha256 $v.unifi.insecureSkipVerify -}}
{{- fail "set unifi.certSha256 or unifi.insecureSkipVerify, not both" -}}
{{- end -}}
{{- if not (or $v.unifi.certSha256 $v.unifi.insecureSkipVerify) -}}
{{- fail "unifi.certSha256 is required unless unifi.insecureSkipVerify" -}}
{{- end -}}
{{- if and $v.unifi.certSha256 (not (regexMatch "^[0-9A-Fa-f]{64}$" (replace ":" "" (toString $v.unifi.certSha256)))) -}}
{{- fail "unifi.certSha256 must be 64 hex characters, colons allowed" -}}
{{- end -}}
{{- $emailClaim := default "email" $v.oidc.emailClaim -}}
{{- if and (ne $emailClaim "email") $v.oidc.requireVerifiedEmail -}}
{{- fail "oidc.emailClaim other than email needs oidc.requireVerifiedEmail=false, email_verified only describes email" -}}
{{- end -}}
{{- if not $v.oidc.issuer -}}{{- fail "oidc.issuer is required" -}}{{- end -}}
{{- if not $v.oidc.clientId -}}{{- fail "oidc.clientId is required" -}}{{- end -}}
{{- if not $v.oidc.clientSecret.existingSecret -}}{{- fail "oidc.clientSecret.existingSecret is required" -}}{{- end -}}
{{- if and $v.accounts.map $v.accounts.existingConfigMap -}}
{{- fail "set accounts.map or accounts.existingConfigMap, not both" -}}
{{- end -}}
{{- $seen := dict -}}
{{- range $email, $user := $v.accounts.map -}}
{{- if not (include "phantasma.validKey" (toString $user)) -}}
{{- fail (printf "accounts.map: username %q for %s may only contain letters, digits, '.', '_' and '-', up to 64, not '.', '..' or ending in .sub" (toString $user) $email) -}}
{{- end -}}
{{- $key := lower (trim $email) -}}
{{- if not (regexMatch "^[[:ascii:]]*@[[:ascii:]]*$" $key) -}}
{{- fail (printf "accounts.map: key %q must be an ASCII email address" $email) -}}
{{- end -}}
{{- if hasKey $seen $key -}}
{{- fail (printf "accounts.map lists %q more than once" $key) -}}
{{- end -}}
{{- $_ := set $seen $key true -}}
{{- end -}}
{{- $hasRoleMap := include "phantasma.hasRoleMap" . -}}
{{- if and (not $v.requiredGroup) (not $hasRoleMap) -}}
{{- fail "requiredGroup is required unless provision.roleMap is set" -}}
{{- end -}}
{{- if and (not $v.provision.enabled) (not (include "phantasma.hasAccounts" .)) -}}
{{- fail "accounts.map or accounts.existingConfigMap is required unless provision.enabled" -}}
{{- end -}}
{{- /* TLS */ -}}
{{- if and $v.tls.certificate.enabled $v.tls.existingSecret -}}
{{- fail "set tls.existingSecret or tls.certificate.enabled, not both" -}}
{{- end -}}
{{- if not (or $v.tls.certificate.enabled $v.tls.existingSecret) -}}
{{- fail "tls.existingSecret is required unless tls.certificate.enabled" -}}
{{- end -}}
{{- if and $v.tls.certificate.enabled (not $v.tls.certificate.issuerRef.name) -}}
{{- fail "tls.certificate.issuerRef.name is required when tls.certificate.enabled" -}}
{{- end -}}
{{- if and $v.tls.ca.configMap $v.tls.ca.secret -}}
{{- fail "set tls.ca.configMap or tls.ca.secret, not both" -}}
{{- end -}}
{{- if not (or $v.tls.ca.configMap $v.tls.ca.secret) -}}
{{- fail "tls.ca.configMap or tls.ca.secret is required" -}}
{{- end -}}
{{- if and $v.tls.clientCa.configMap $v.tls.clientCa.secret -}}
{{- fail "set tls.clientCa.configMap or tls.clientCa.secret, not both" -}}
{{- end -}}
{{- if not (or $v.tls.clientCa.configMap $v.tls.clientCa.secret) -}}
{{- fail "tls.clientCa.configMap or tls.clientCa.secret is required: the CA that issues the gateway's client certificate" -}}
{{- end -}}
{{- if and $v.tls.backendCa.configMap $v.tls.backendCa.secret -}}
{{- fail "set tls.backendCa.configMap or tls.backendCa.secret, not both" -}}
{{- end -}}
{{- if and $v.backendTLSPolicy.enabled (not (or $v.tls.backendCa.configMap $v.tls.backendCa.secret)) -}}
{{- fail "tls.backendCa.configMap or tls.backendCa.secret is required when backendTLSPolicy.enabled: the CA that issued phantasma's server certificate" -}}
{{- end -}}
{{- if and $v.gatewayClientCertificate.enabled (not (or $v.gatewayClientCertificate.issuerRef.name $v.tls.certificate.issuerRef.name)) -}}
{{- fail "gatewayClientCertificate.issuerRef.name or tls.certificate.issuerRef.name is required when gatewayClientCertificate.enabled" -}}
{{- end -}}
{{- /* Password store */ -}}
{{- $source := $v.passwords.source -}}
{{- if not (has $source (list "files" "kubernetes" "vault")) -}}
{{- fail (printf "passwords.source must be files, kubernetes or vault (got %q)" $source) -}}
{{- end -}}
{{- if eq $source "files" -}}
{{- if and $v.passwords.files.existingSecret $v.passwords.files.existingClaim -}}
{{- fail "set passwords.files.existingSecret or passwords.files.existingClaim, not both" -}}
{{- end -}}
{{- if not (or $v.passwords.files.existingSecret $v.passwords.files.existingClaim) -}}
{{- fail "passwords.files.existingSecret or passwords.files.existingClaim is required with passwords.source=files" -}}
{{- end -}}
{{- if and $v.provision.enabled $v.passwords.files.existingSecret -}}
{{- fail "provision.enabled needs a writable password store: a Secret volume is read-only. Use passwords.source kubernetes or vault, or passwords.files.existingClaim" -}}
{{- end -}}
{{- if $v.provision.enabled -}}
{{- if not $v.passwords.files.bindingsClaim -}}
{{- fail "passwords.files.bindingsClaim is required with provision.enabled and passwords.source=files" -}}
{{- end -}}
{{- if eq $v.passwords.files.bindingsClaim $v.passwords.files.existingClaim -}}
{{- fail "passwords.files.bindingsClaim must differ from passwords.files.existingClaim" -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if eq $source "kubernetes" -}}
{{- if not $v.passwords.kubernetes.secretName -}}
{{- fail "passwords.kubernetes.secretName is required with passwords.source=kubernetes" -}}
{{- end -}}
{{- if $v.provision.enabled -}}
{{- if not $v.passwords.kubernetes.bindingsSecretName -}}
{{- fail "passwords.kubernetes.bindingsSecretName is required with provision.enabled and passwords.source=kubernetes" -}}
{{- end -}}
{{- if eq $v.passwords.kubernetes.bindingsSecretName $v.passwords.kubernetes.secretName -}}
{{- fail "passwords.kubernetes.bindingsSecretName must differ from passwords.kubernetes.secretName" -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if eq $source "vault" -}}
{{- if not $v.passwords.vault.addr -}}{{- fail "passwords.vault.addr is required with passwords.source=vault" -}}{{- end -}}
{{- if not (hasPrefix "https://" $v.passwords.vault.addr) -}}{{- fail "passwords.vault.addr must start with https://" -}}{{- end -}}
{{- if not $v.passwords.vault.role -}}{{- fail "passwords.vault.role is required with passwords.source=vault" -}}{{- end -}}
{{- if $v.provision.enabled -}}
{{- $pw := trimAll "/" (default "phantasma" $v.passwords.vault.pathPrefix) -}}
{{- $bind := trimAll "/" (default "phantasma-bindings" $v.passwords.vault.bindingsPathPrefix) -}}
{{- if eq $pw $bind -}}
{{- fail "passwords.vault.bindingsPathPrefix must differ from passwords.vault.pathPrefix" -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- /* Replicas */ -}}
{{- if lt (int $v.replicaCount) 1 -}}
{{- fail "replicaCount must be at least 1" -}}
{{- end -}}
{{- if and (gt (int $v.replicaCount) 1) (or $v.provision.enabled $v.passwords.files.existingClaim) -}}
{{- fail "replicaCount must be 1 with provision.enabled or passwords.files.existingClaim" -}}
{{- end -}}
{{- /* Provisioning */ -}}
{{- if $v.provision.enabled -}}
{{- include "phantasma.validateProvision" . -}}
{{- else if or $v.provision.roleMap.rules $v.provision.roleMap.existingConfigMap -}}
{{- fail "provision.roleMap needs provision.enabled" -}}
{{- end -}}
{{- /* Gateway resources */ -}}
{{- if and $v.httpRoute.enabled (not $v.httpRoute.parentRefs) -}}
{{- fail "httpRoute.parentRefs must list at least one Gateway when httpRoute.enabled" -}}
{{- end -}}
{{- if and $v.forwardAuth.signInRoute.enabled (not $v.httpRoute.parentRefs) -}}
{{- fail "forwardAuth.signInRoute uses httpRoute.parentRefs, which must list at least one Gateway" -}}
{{- end -}}
{{- if or $v.forwardAuth.signInRoute.enabled $v.forwardAuth.referenceGrant.enabled $v.envoyGateway.securityPolicy.enabled -}}
{{- if not (and $v.forwardAuth.service.name $v.forwardAuth.service.port) -}}
{{- fail "forwardAuth.service.name and forwardAuth.service.port are required by the sign-in route, ReferenceGrant and SecurityPolicy" -}}
{{- end -}}
{{- end -}}
{{- if and $v.forwardAuth.signInRoute.enabled (not $v.forwardAuth.signInRoute.pathPrefix) -}}
{{- fail "forwardAuth.signInRoute.pathPrefix is required when forwardAuth.signInRoute.enabled" -}}
{{- end -}}
{{- if $v.envoyGateway.securityPolicy.enabled -}}
{{- if not $v.envoyGateway.securityPolicy.path -}}
{{- fail "envoyGateway.securityPolicy.path is required when envoyGateway.securityPolicy.enabled" -}}
{{- end -}}
{{- if not $v.httpRoute.enabled -}}
{{- fail "envoyGateway.securityPolicy.enabled gates the /sso/ route and needs httpRoute.enabled" -}}
{{- end -}}
{{- end -}}
{{- if and $v.networkPolicy.enabled (not $v.networkPolicy.from) -}}
{{- fail "networkPolicy.from must list the gateway's pods when networkPolicy.enabled" -}}
{{- end -}}
{{- end }}

{{- define "phantasma.validateProvision" -}}
{{- $p := .Values.provision -}}
{{- if not $p.provisionerUsername -}}
{{- fail "provision.provisionerUsername is required when provision.enabled" -}}
{{- end -}}
{{- if and $p.roleMap.rules $p.roleMap.existingConfigMap -}}
{{- fail "set provision.roleMap.rules or provision.roleMap.existingConfigMap, not both" -}}
{{- end -}}
{{- $prefix := default "sso-" $p.prefix -}}
{{- if not (regexMatch "^[A-Za-z0-9._-]{3,20}$" $prefix) -}}
{{- fail "provision.prefix needs 3 to 20 characters from letters, digits, '.', '_' and '-'" -}}
{{- end -}}
{{- $provKey := default $p.provisionerUsername $p.provisionerPasswordKey -}}
{{- $ownerKey := default $p.superAdmin.ownerUsername $p.superAdmin.ownerPasswordKey -}}
{{- if or (not (include "phantasma.validKey" $provKey)) (and $ownerKey (not (include "phantasma.validKey" $ownerKey))) -}}
{{- fail "provision.provisionerPasswordKey and provision.superAdmin.ownerPasswordKey may only use letters, digits, '.', '_' and '-', not '.', '..' or ending in .sub" -}}
{{- end -}}
{{- $reserved := compact (list $p.provisionerUsername $p.superAdmin.ownerUsername $provKey $ownerKey) -}}
{{- range $email, $user := .Values.accounts.map -}}
{{- if or (has (toString $user) $reserved) (hasPrefix $prefix (toString $user)) -}}
{{- fail (printf "accounts.map: account for %s must not be the provisioner, the owner, one of their password keys, or start with the managed-account prefix %q" $email $prefix) -}}
{{- end -}}
{{- end -}}
{{- if lt (int $p.maxRemovals) 0 -}}
{{- fail "provision.maxRemovals must be 0 (app default) or more" -}}
{{- end -}}
{{- if and (has $p.directory.type (list "authentik" "keycloak")) (ne (default "email" .Values.oidc.emailClaim) "email") -}}
{{- fail (printf "provision.directory.type=%s lists people by their email attribute, so oidc.emailClaim must be email" $p.directory.type) -}}
{{- end -}}
{{- if hasPrefix $prefix $p.provisionerUsername -}}
{{- fail (printf "provision.provisionerUsername must not start with the managed-account prefix %q" $prefix) -}}
{{- end -}}
{{- if and $p.superAdmin.ownerUsername (hasPrefix $prefix $p.superAdmin.ownerUsername) -}}
{{- fail (printf "provision.superAdmin.ownerUsername must not start with the managed-account prefix %q" $prefix) -}}
{{- end -}}
{{- $mode := $p.superAdmin.mode -}}
{{- if and $mode (not (has $mode (list "owner" "notify" "deny"))) -}}
{{- fail (printf "provision.superAdmin.mode must be owner, notify or deny (got %q)" $mode) -}}
{{- end -}}
{{- if and (eq $mode "owner") (not $p.superAdmin.ownerUsername) -}}
{{- fail "provision.superAdmin.mode=owner needs provision.superAdmin.ownerUsername" -}}
{{- end -}}
{{- if and (has $mode (list "notify" "deny")) $p.superAdmin.ownerUsername -}}
{{- fail (printf "provision.superAdmin.ownerUsername must be empty with provision.superAdmin.mode=%s" $mode) -}}
{{- end -}}
{{- range $i, $r := $p.roleMap.rules -}}
{{- if not (and $r.group $r.role) -}}
{{- fail (printf "provision.roleMap.rules[%d] needs group and role" $i) -}}
{{- end -}}
{{- if and (eq $mode "notify") (eq (lower $r.role) "super admin") (not $r.fallbackRole) -}}
{{- fail (printf "provision.roleMap.rules[%d] (%s) is a Super Admin rule and needs fallbackRole with provision.superAdmin.mode=notify" $i $r.group) -}}
{{- end -}}
{{- end -}}
{{- $d := $p.directory -}}
{{- if not (has $d.type (list "authentik" "keycloak" "http" "file" "none")) -}}
{{- fail (printf "provision.directory.type must be authentik, keycloak, http, file or none (got %q)" $d.type) -}}
{{- end -}}
{{- if and (has $d.type (list "authentik" "keycloak" "http")) (not $d.url) -}}
{{- fail (printf "provision.directory.url is required with provision.directory.type=%s" $d.type) -}}
{{- end -}}
{{- if and $d.url (not (regexMatch "^https?://[^/]" $d.url)) -}}
{{- fail "provision.directory.url must be an http or https URL" -}}
{{- end -}}
{{- if and (eq $d.type "authentik") (not $d.token.existingSecret) -}}
{{- fail "provision.directory.token.existingSecret is required with provision.directory.type=authentik" -}}
{{- end -}}
{{- if eq $d.type "keycloak" -}}
{{- if not $d.realm -}}{{- fail "provision.directory.realm is required with provision.directory.type=keycloak" -}}{{- end -}}
{{- if not $d.clientId -}}{{- fail "provision.directory.clientId is required with provision.directory.type=keycloak" -}}{{- end -}}
{{- if not $d.clientSecret.existingSecret -}}{{- fail "provision.directory.clientSecret.existingSecret is required with provision.directory.type=keycloak" -}}{{- end -}}
{{- end -}}
{{- if and (eq $d.type "file") (not $d.file.existingConfigMap) -}}
{{- fail "provision.directory.file.existingConfigMap is required with provision.directory.type=file" -}}
{{- end -}}
{{- end }}

{{/* A UniFi username or password-store key phantasma accepts: "true" or empty */}}
{{- define "phantasma.validKey" -}}
{{- if and (regexMatch "^[A-Za-z0-9._-]{1,64}$" .) (ne . ".") (ne . "..") (not (hasSuffix ".sub" .)) }}true{{ end -}}
{{- end }}

{{/* Directory token Secret, when the directory type reads one */}}
{{- define "phantasma.directoryToken" -}}
{{- $d := .Values.provision.directory -}}
{{- if and .Values.provision.enabled (has $d.type (list "authentik" "http")) $d.token.existingSecret }}true{{ end -}}
{{- end }}
