# NetBird configuration, as CRs

Replaces `1.argo/terra/vpn` with [weebo-netbird](https://github.com/weebo-si-operator/weebo-netbird).
Nothing here is deployed until the flags of `1.argo/helm/vpn/values.yaml` are set.

The objects that exist are taken over in place: same ids, same setup keys, no peer to
register again. Every CR is `deletionPolicy: Orphan`: deleting one leaves NetBird alone.

## Switching over

1. **Access to the operator's packages.** `weebo-netbird-operator` and
   `charts/weebo-netbird` are private on ghcr.io: make them public, or give Argo CD
   the registry's credentials and set `netbirdOperator.imagePullSecrets`.
2. **The operator's token.** In the NetBird dashboard, create a service user
   `weebo-netbird-operator` (role admin) and a token for it, then:

   ```bash
   read -rs TOKEN
   printf %s "$TOKEN" | task k -- -n vpn create secret generic netbird-operator-token --from-file=token=/dev/stdin
   ```

3. **Deploy the operator**: `netbirdOperator.enabled: true`, `config` still `false`.
   The Vault role comes from `1.argo/terra/vault/terra-map/netbird-operator.tf`.
4. **Pause and import.** `paused.sh` finds each object's id by name and stops if one is
   missing or double. It needs the same token.

   ```bash
   export KUBECONFIG=0.config/kubeconfig.yaml
   NETBIRD_TOKEN="$TOKEN" 1.argo/netbird/paused.sh > .tmp/paused.yaml
   kubectl apply -f 1.argo/netbird/instance.yaml
   kubectl get netbirdinstance weebo5               # Ready
   kubectl apply --server-side -f .tmp/paused.yaml
   kubectl -n vpn create token weebo-netbird > .tmp/jwt
   weebo-netbird-importer --dry-run --vault-jwt-file .tmp/jwt
   ```

   Expected: `37 can be adopted, 0 refused`, and `clientSecret` of the identity
   provider as the only drift. The importer must reach `vault.vault:8200` and
   `netbird-management.vpn`: run it from the VPN. Then the same without `--dry-run`.
5. **Check**: the 37 CRs are `Ready`, and nothing was created in NetBird.
6. **Hand over to Argo CD**: `netbirdOperator.config: true`. Never before step 5: a CR
   without its id makes the operator create a second object.
7. **Stop Terraform**: delete `1.argo/helm/vpn/templates/terra-config.yaml`, then the
   Application (the `vpn` one doesn't prune): `kubectl -n argocd delete application terra-vpn`.
   **Never empty the `.tf` files instead**: the Job would destroy what they described.

## Going back

Until step 7, delete the CRs: Terraform still manages everything. After it, put
`terra-config.yaml` back: its state is still in the `terra-job-vpn` volume.
