# Red Hat Developer Hub, on a test instance on andalusia.
#
# RHDH is not installed anywhere permanently. This client is for a throwaway
# instance, to check that sign-in through MOC SSO works on a FIPS cluster
# (RHDH's CSV is flagged fips-compliant: false, so whether it behaves under FIPS
# is the thing being tested). It is meant to be removed with the instance.
#
# Same shape as the Quay client: standard flow only. RHDH's OIDC auth provider
# redirects a browser here and reads the code back, so it needs no service
# account, device grant or password grant.
resource "keycloak_openid_client" "rhdh_andalusia_test" {
  realm_id  = keycloak_realm.moc.id
  client_id = "rhdh-andalusia-test"
  name      = "Red Hat Developer Hub test instance (andalusia)"
  enabled   = true

  access_type               = "CONFIDENTIAL"
  client_authenticator_type = "client-secret"

  standard_flow_enabled        = true
  implicit_flow_enabled        = false
  direct_access_grants_enabled = false
  service_accounts_enabled     = false

  # Backstage's OIDC provider calls back to <backend.baseUrl>/api/auth/oidc/handler/frame.
  valid_redirect_uris = [
    "https://backstage-rhdh-rhdh-test.apps.andalusia.hcp.nist.int.massopen.cloud/api/auth/oidc/handler/frame",
  ]
  valid_post_logout_redirect_uris = [
    "https://backstage-rhdh-rhdh-test.apps.andalusia.hcp.nist.int.massopen.cloud/",
  ]
  web_origins = []
}

resource "keycloak_openid_client_default_scopes" "rhdh_andalusia_test" {
  realm_id  = keycloak_realm.moc.id
  client_id = keycloak_openid_client.rhdh_andalusia_test.id

  default_scopes = [
    "profile",
    "email",
    keycloak_openid_client_scope.openid.name,
    keycloak_openid_client_scope.groups.name,
  ]
}

resource "aws_secretsmanager_secret" "rhdh_andalusia_test_oidc" {
  count = var.use_secrets_manager ? 1 : 0

  # Must match cluster/*/keycloak-oidc* : the only prefix this repo's GitHub
  # Actions role may write (rw_secret_prefixes in moc-aws).
  name                    = "cluster/andalusia/keycloak-oidc-rhdh"
  description             = "Keycloak client_id and client_secret for the Red Hat Developer Hub test instance on andalusia"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "rhdh_andalusia_test_oidc" {
  count = var.use_secrets_manager ? 1 : 0

  secret_id = aws_secretsmanager_secret.rhdh_andalusia_test_oidc[0].id
  secret_string = jsonencode({
    client_id     = keycloak_openid_client.rhdh_andalusia_test.client_id
    client_secret = keycloak_openid_client.rhdh_andalusia_test.client_secret
  })
}
