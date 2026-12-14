# The setup keys weebo-netbird publishes, at the paths 1.argo/terra/vpn wrote them.
# `metadata` is where it records which CR owns a key (custom_metadata).
locals {
  netbird_setup_key_paths = [
    "exit-node-base/vpn-exit-node",
    "exit-node-user/vpn-exit-node",
    "reserved/vpn-exit-node",
    "reserved-lab/vpn-exit-node",
    "risym/vpn",
  ]
}

resource "vault_policy" "netbird_operator" {
  name = "netbird_operator"

  policy = join("\n", [for p in local.netbird_setup_key_paths : <<EOT
path "${vault_mount.main-vault.path}/data/${p}" {
  capabilities = ["create", "read", "update", "delete"]
}
path "${vault_mount.main-vault.path}/metadata/${p}" {
  capabilities = ["create", "read", "update", "delete"]
}
EOT
  ])
}

resource "vault_kubernetes_auth_backend_role" "netbird_operator" {
  role_name                        = "netbird-operator"
  bound_service_account_names      = ["weebo-netbird"]
  bound_service_account_namespaces = ["vpn"]
  token_ttl                        = 3600
  token_policies                   = [vault_policy.netbird_operator.name]
}
