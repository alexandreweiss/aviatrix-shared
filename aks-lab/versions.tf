terraform {
  required_version = ">=1.0"

  required_providers {
    aviatrix = {
      source  = "aviatrixsystems/aviatrix"
      version = ">= 10.1.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = "~>1.5"
    }
    azurerm = {
      source = "hashicorp/azurerm"
      # version = "~>3.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~>2.17"
    }
    random = {
      source  = "hashicorp/random"
      version = "~>3.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "0.9.1"
    }
  }
}

provider "azurerm" {
  resource_provider_registrations = "none"
  subscription_id                 = var.azure_subscription_id
  features {}
}

provider "aviatrix" {
  controller_ip           = data.dns_a_record_set.controller_ip.addrs[0]
  username                = "admin"
  password                = var.admin_password
  skip_version_validation = true
}

# Helm talks to the first AKS cluster (aks_cluster_qty > 1 would need one provider alias per cluster)
provider "helm" {
  kubernetes {
    host                   = try(azurerm_kubernetes_cluster.k8s[0].kube_config[0].host, null)
    cluster_ca_certificate = try(base64decode(azurerm_kubernetes_cluster.k8s[0].kube_config[0].cluster_ca_certificate), null)
    client_certificate     = try(base64decode(azurerm_kubernetes_cluster.k8s[0].kube_config[0].client_certificate), null)
    client_key             = try(base64decode(azurerm_kubernetes_cluster.k8s[0].kube_config[0].client_key), null)
  }
}

provider "helm" {
  alias = "cilium"
  kubernetes {
    host                   = try(azurerm_kubernetes_cluster.cilium[0].kube_config[0].host, null)
    cluster_ca_certificate = try(base64decode(azurerm_kubernetes_cluster.cilium[0].kube_config[0].cluster_ca_certificate), null)
    client_certificate     = try(base64decode(azurerm_kubernetes_cluster.cilium[0].kube_config[0].client_certificate), null)
    client_key             = try(base64decode(azurerm_kubernetes_cluster.cilium[0].kube_config[0].client_key), null)
  }
}
