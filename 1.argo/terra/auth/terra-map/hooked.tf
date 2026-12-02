# hooked hub (weebo5GitOpsInternal: 1.helm/hooked). oauth2-proxy sits in
# front of it as a Traefik forwardAuth: a confidential OIDC client, for
# weebo_admin only. hooked trusts the access token oauth2-proxy passes on,
# checked against the signing certificate below; without it (the node routes,
# an expired token) hooked asks for its own password.

# oauth2-proxy's cookie secret: 32 bytes for AES-256.
resource "random_password" "hooked_oauth2_cookie" {
  length  = 32
  special = false
}

resource "authentik_provider_oauth2" "hooked" {
  name               = "hooked"
  client_id          = "hooked"
  invalidation_flow  = data.authentik_flow.default-invalidation-flow.id
  authorization_flow = data.authentik_flow.default-authorization-flow.id
  signing_key        = data.authentik_certificate_key_pair.generated.id
  client_type        = "confidential"
  # hooked accepts the access token until it expires, then asks for its own
  # password: as long as oauth2-proxy's session (--cookie-expire).
  access_token_validity = "hours=24"
  # Authentik 2026.8 validates this list at /authorize (see notify.tf).
  grant_types = [
    "authorization_code",
    "refresh_token",
  ]
  allowed_redirect_uris = [
    {
      matching_mode = "strict",
      url           = "https://hooked.weebo.fr/oauth2/callback",
    },
  ]
  property_mappings = [
    data.authentik_property_mapping_provider_scope.scope-email.id,
    data.authentik_property_mapping_provider_scope.scope-profile.id,
    data.authentik_property_mapping_provider_scope.scope-openid.id,
  ]
}

resource "authentik_application" "hooked" {
  name              = "hooked"
  slug              = "hooked"
  protocol_provider = authentik_provider_oauth2.hooked.id
  meta_launch_url   = "https://hooked.weebo.fr"
}

# Sessions run commands in the pod: admins only.
resource "authentik_policy_binding" "hooked-access" {
  target = authentik_application.hooked.uuid
  group  = authentik_group.weebo_admin.id
  order  = 0
}

# Read by ESO in the hooked namespace (auth-read).
resource "vault_kv_secret_v2" "hooked_oauth2" {
  mount = "mv"
  name  = "hooked/oauth2"
  data_json = jsonencode(
    {
      CLIENT_ID     = authentik_provider_oauth2.hooked.client_id,
      CLIENT_SECRET = authentik_provider_oauth2.hooked.client_secret,
      COOKIE_SECRET = random_password.hooked_oauth2_cookie.result,
      ISSUER_URL    = "https://auth.batleforc.fr/application/o/${authentik_application.hooked.slug}/",
      # The provider's signing key: hooked verifies the access tokens with it.
      SIGNING_CERT = data.authentik_certificate_key_pair.generated.certificate_data,
    }
  )
}
