# Onboard the AKS cluster to Aviatrix (Distributed Cloud Firewall for Kubernetes)
# https://docs.aviatrix.com/docs/enterprise/10.1/guides/security/dcf/kubernetes-onboard-aks

# Step 2: Aviatrix chart installs the avx-controller ClusterRole/Binding and the Aviatrix CRDs.
# Local accounts auth (AKS default), so no role.subject override needed.
resource "helm_release" "k8s_firewall" {
  name       = "k8s-firewall"
  repository = "https://aviatrixsystems.github.io/k8s-firewall-charts"
  chart      = "k8s-firewall"
  version    = "10.1.0"

  depends_on = [azurerm_kubernetes_cluster.k8s]
}

# Step 3: register the cluster. cluster_id must be the lowercased AKS resource ID.
resource "aviatrix_kubernetes_cluster" "aks" {
  cluster_id          = lower(azurerm_kubernetes_cluster.k8s[0].id)
  use_csp_credentials = true

  depends_on = [helm_release.k8s_firewall]
}

# --- Cilium cluster ---
resource "helm_release" "k8s_firewall_cilium" {
  count    = var.enable_cilium_cluster ? 1 : 0
  provider = helm.cilium

  name       = "k8s-firewall"
  repository = "https://aviatrixsystems.github.io/k8s-firewall-charts"
  chart      = "k8s-firewall"
  version    = "10.1.0"

  depends_on = [azurerm_kubernetes_cluster.cilium]
}

resource "aviatrix_kubernetes_cluster" "cilium" {
  count = var.enable_cilium_cluster ? 1 : 0

  cluster_id          = lower(azurerm_kubernetes_cluster.cilium[0].id)
  use_csp_credentials = true

  depends_on = [helm_release.k8s_firewall_cilium]
}
