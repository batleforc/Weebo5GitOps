# hooked hub (weebo5GitOpsInternal: 1.helm/hooked). The owner's password,
# read by ESO in the hooked namespace (auth-read) and written to hooked's
# auth.json by the chart's config init container. Read it from Vault to sign
# in.
resource "random_password" "hooked_owner" {
  length  = 32
  special = false
}

resource "vault_kv_secret_v2" "hooked_auth" {
  mount = vault_mount.main-vault.path
  name  = "hooked/auth"
  data_json = jsonencode(
    {
      PASSWORD = random_password.hooked_owner.result,
    }
  )
}
