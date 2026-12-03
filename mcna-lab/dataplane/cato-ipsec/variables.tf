variable "cato_api_key" {
  description = "Cato API key"
  type        = string
  sensitive   = true
}

variable "cato_account_id" {
  description = "Cato account ID"
  type        = string
}

variable "admin_password" {
  description = "Aviatrix controller admin password"
  type        = string
  sensitive   = true
}

variable "controller_fqdn" {
  description = "FQDN or IP of the Aviatrix Controller"
  type        = string
  sensitive   = true
}

variable "cato_ipsec_psk" {
  description = "Pre shared key shared by all Cato <-> spoke tunnels"
  type        = string
  sensitive   = true
}

variable "cato_site_name" {
  description = "New Cato IPsec site for the MyApp2 spoke"
  type        = string
  default     = "azure-central-india-myapp2"
}

variable "cato_native_network_range" {
  description = "Cato site native range: the network behind the site (here the BGP spoke VNet CIDR)"
  type        = string
  default     = "10.10.6.0/23"
}

variable "cato_asn" {
  type    = number
  default = 65111
}

variable "cato_transit_site_name" {
  description = "Existing Cato IPsec site holding the tunnels to the Aviatrix transit (imported, never changed)"
  type        = string
  default     = "azure-central-india"
}

variable "enable_dcf_stateful_test" {
  description = "Create the temporary DCF rules used to test statefulness with asymmetric paths"
  type        = bool
  default     = false
}

variable "enable_dcf_allweb_rule" {
  description = "Create the DCF rule that permits web (AllWeb web group) egress for the Gatus VMs, at the top of the policy list"
  type        = bool
  default     = false
}

# ---- Session 2: spoke and transit never share a PoP. Each device connects to the Cato public IPs
# ---- listed here, one connection per PoP (1st = primary PoP, next = backup PoP).
variable "spoke_pop_ips" {
  description = "Cato public IPs (one per PoP) the MyApp2 spoke connects to; 1st is the primary PoP"
  type        = list(string)
  default     = ["113.30.136.81", "113.30.132.26"] # Mumbai, Chennai
}

variable "transit_pop_ips" {
  description = "Cato public IPs (one per PoP) the transit connects to; must be different PoPs than the spoke's"
  type        = list(string)
  default     = ["113.30.135.85", "140.82.197.201"] # Singapore (primary), Dubai (backup). New Delhi flapped, released.
}

variable "spoke_backup_prepend" {
  description = "AS path prepended by the spoke on every backup-PoP connection (all but the first PoP)"
  type        = list(string)
  default     = ["65012", "65012", "65012"]
}

variable "transit_backup_prepend" {
  description = "AS path prepended by the transit on every backup-PoP connection (all but the first PoP)"
  type        = list(string)
  default     = ["65007", "65007", "65007"]
}

variable "spoke_primary_prepend" {
  description = "AS path prepended by the spoke on the connection to its FIRST (primary) PoP (test of the inverted preference)"
  type        = list(string)
  default     = []
}

variable "transit_primary_prepend" {
  description = "AS path prepended by the transit on the connection to its FIRST (primary) PoP (test of the inverted preference)"
  type        = list(string)
  default     = []
}
