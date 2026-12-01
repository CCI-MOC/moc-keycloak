# The MOC Quay registry (MOC-issues #812, #846).
#
# Quay has no OpenShift auth mode -- its AUTHENTICATION_TYPE enum is
# Database, LDAP, JWT, Keystone, OIDC, AppToken -- so unlike the ACS console
# it cannot delegate to a cluster's own OAuth and needs a client here. It
# ships a named rhsso OIDC service, so Keycloak is a first-class target
# rather than a generic fallback.
#
# This is deliberately not the openshift-oidc module. That module is shaped
# for clusters: it keys the client on a cluster name and enables service
# accounts and direct access grants, none of which a registry's browser
# login wants.
#
# Standard flow only. Quay redirects a browser here and reads the code back;
# it never needs a service account, a device grant or a password grant.
resource "keycloak_openid_client" "quay" {
  realm_id  = keycloak_realm.moc.id
  client_id = "quay-compliant-dev-infra"
  name      = "MOC Quay registry (compliant-dev-infra)"
  enabled   = true

  access_type               = "CONFIDENTIAL"
  client_authenticator_type = "client-secret"

  standard_flow_enabled        = true
  implicit_flow_enabled        = false
  direct_access_grants_enabled = false
  service_accounts_enabled     = false

  # Quay's OIDC callback is /oauth2/<service>/callback, where <service> is the
  # lowercased prefix of the *_LOGIN_CONFIG block in its config bundle. The
  # chart in oac-apps names that block MOCSSO_LOGIN_CONFIG, so the path is
  # /oauth2/mocsso/callback. These have to agree or the redirect is rejected.
  valid_redirect_uris = [
    "https://registry.apps.compliant-dev-infra.nist.int.massopen.cloud/oauth2/mocsso/callback",
  ]
  valid_post_logout_redirect_uris = [
    "https://registry.apps.compliant-dev-infra.nist.int.massopen.cloud/",
  ]
  web_origins = []
}

# groups is here so that who administers the registry can be a question about
# Keycloak group membership rather than a list of usernames kept in git. Quay
# takes SUPER_USERS as usernames, so whether it can consume the claim that way
# is still open (MOC-issues #846); emitting it costs nothing and not emitting
# it would foreclose the option.
resource "keycloak_openid_client_default_scopes" "quay" {
  realm_id  = keycloak_realm.moc.id
  client_id = keycloak_openid_client.quay.id

  default_scopes = [
    "profile",
    keycloak_openid_client_scope.openid.name,
    keycloak_openid_client_scope.groups.name,
  ]
}

# Read by the oac-apps quay chart through an ExternalSecret, which renders it
# into Quay's config bundle. Same shape the cluster clients use, so nothing
# new has to be taught to read it.
resource "aws_secretsmanager_secret" "quay_oidc" {
  count = var.use_secrets_manager ? 1 : 0

  # Must match cluster/*/keycloak-oidc* : that is the only prefix this repo's
  # GitHub Actions role may write, set as rw_secret_prefixes in moc-aws. A
  # name outside it fails the apply with AccessDeniedException on
  # CreateSecret, after the Keycloak client has already been created.
  name                    = "cluster/compliant-dev-infra/keycloak-oidc-quay"
  description             = "Keycloak client_id and client_secret for the MOC Quay registry on compliant-dev-infra"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "quay_oidc" {
  count = var.use_secrets_manager ? 1 : 0

  secret_id = aws_secretsmanager_secret.quay_oidc[0].id
  secret_string = jsonencode({
    client_id     = keycloak_openid_client.quay.client_id
    client_secret = keycloak_openid_client.quay.client_secret
  })
}
