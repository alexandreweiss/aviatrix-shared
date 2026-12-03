# Session 2 design: the MyApp2 spoke and the transit never use the same Cato PoP.
# Each device connects (both of its gateways, 2 tunnels) to one Cato public IP per PoP, with one
# Aviatrix connection per PoP so that an AS-path prepend can be set on the backup PoP only.
# Cato metrics stay at their default (100). One PSK variable for everything.

data "dns_a_record_set" "controller_ip" {
  host = var.controller_fqdn
}

data "tfe_outputs" "dataplane" {
  organization = "ananableu"
  workspace    = "aviatrix-shared"
}

data "tfe_outputs" "spoke" {
  organization = "ananableu"
  workspace    = "aviatrix-shared-spoke"
}

data "cato_allocatedIp" "pops" {
  name_filter = distinct(concat(var.spoke_pop_ips, var.transit_pop_ips))
}

data "cato_siteLocation" "pune" {
  filters = [
    {
      field     = "city"
      search    = "Pune"
      operation = "startsWith"
    },
    {
      field     = "country_name"
      search    = "India"
      operation = "contains"
    },
  ]
}

locals {
  spoke = nonsensitive(data.tfe_outputs.spoke.values.spoke_app2.spoke_gateway)

  # Cato allocated IP id per public IP
  pop_id = { for i in data.cato_allocatedIp.pops.items : i.name => i.id }

  # Tunnel /30s (site = Aviatrix side, cato = Cato side). Index 0 = primary PoP, 1 = backup PoP.
  spoke_tunnel_plan = [
    [
      { public_site_ip = local.spoke.eip, site = "192.168.20.17", cato = "192.168.20.18" },
      { public_site_ip = local.spoke.ha_eip, site = "192.168.20.21", cato = "192.168.20.22" },
    ],
    [
      { public_site_ip = local.spoke.eip, site = "192.168.20.25", cato = "192.168.20.26" },
      { public_site_ip = local.spoke.ha_eip, site = "192.168.20.29", cato = "192.168.20.30" },
    ],
  ]
  transit_tunnel_plan = [
    [
      { public_site_ip = "135.13.176.96", site = "192.168.20.1", cato = "192.168.20.2" },
      { public_site_ip = "20.204.189.186", site = "192.168.20.5", cato = "192.168.20.6" },
    ],
    [
      { public_site_ip = "135.13.176.96", site = "192.168.20.9", cato = "192.168.20.10" },
      { public_site_ip = "20.204.189.186", site = "192.168.20.13", cato = "192.168.20.14" },
    ],
  ]

  # One group per PoP actually used: { pop = public IP, gw = [tunnels] }
  spoke_groups   = [for i, ip in var.spoke_pop_ips : { pop = ip, gw = local.spoke_tunnel_plan[i] }]
  transit_groups = [for i, ip in var.transit_pop_ips : { pop = ip, gw = local.transit_tunnel_plan[i] }]

  ike_algo = {
    cipher    = "AES_CBC_256"
    dh_group  = "DH_14_MODP2048"
    integrity = "SHA256"
    prf       = "SHA256"
  }
}

# ------------------------------------------------- Cato site of the TRANSIT (id 228022, imported)
# Name, location, range and type stay as they are in Cato (ignored). The label `spoke` is historical
# (kept to avoid a state move); this is the transit's site.
resource "cato_ipsec_site" "spoke" {
  name                 = var.cato_transit_site_name
  site_type            = "CLOUD_DC"
  description          = "imported"
  native_network_range = "10.10.4.0/23"
  site_location = {
    city         = "Pune"
    country_code = "IN"
    state_code   = "IN-MH"
    timezone     = "Asia/Kolkata"
    address      = ""
  }

  ipsec = {
    connection_mode = "BIDIRECTIONAL"
    init_message    = local.ike_algo
    auth_message    = local.ike_algo
    primary = {
      public_cato_ip_id = local.pop_id[local.transit_groups[0].pop]
      tunnels = [for t in local.transit_groups[0].gw : {
        public_site_ip  = t.public_site_ip
        private_cato_ip = t.cato
        private_site_ip = t.site
        psk             = var.cato_ipsec_psk
        last_mile_bw    = { downstream = 100, upstream = 100 }
      }]
    }
    secondary = length(local.transit_groups) > 1 ? {
      public_cato_ip_id = local.pop_id[local.transit_groups[1].pop]
      tunnels = [for t in local.transit_groups[1].gw : {
        public_site_ip  = t.public_site_ip
        private_cato_ip = t.cato
        private_site_ip = t.site
        psk             = var.cato_ipsec_psk
        last_mile_bw    = { downstream = 100, upstream = 100 }
      }]
    } : null
  }

  lifecycle {
    ignore_changes = [name, site_location, site_type, description, native_network_range]
  }
}

# ---------------------------------------------------- Cato site of the MyApp2 SPOKE (id 229555)
resource "cato_ipsec_site" "myapp2" {
  name                 = var.cato_site_name
  site_type            = "CLOUD_DC"
  description          = "Azure Central India - Aviatrix MyApp2 spoke BGPoIPsec"
  native_network_range = var.cato_native_network_range
  site_location = {
    city         = data.cato_siteLocation.pune.locations[0].city
    country_code = data.cato_siteLocation.pune.locations[0].country_code
    state_code   = data.cato_siteLocation.pune.locations[0].state_code
    timezone     = data.cato_siteLocation.pune.locations[0].timezone[0]
    address      = "Azure Central India"
  }

  ipsec = {
    connection_mode = "BIDIRECTIONAL"
    init_message    = local.ike_algo
    auth_message    = local.ike_algo
    primary = {
      public_cato_ip_id = local.pop_id[local.spoke_groups[0].pop]
      tunnels = [for t in local.spoke_groups[0].gw : {
        public_site_ip  = t.public_site_ip
        private_cato_ip = t.cato
        private_site_ip = t.site
        psk             = var.cato_ipsec_psk
        last_mile_bw    = { downstream = 100, upstream = 100 }
      }]
    }
    secondary = length(local.spoke_groups) > 1 ? {
      public_cato_ip_id = local.pop_id[local.spoke_groups[1].pop]
      tunnels = [for t in local.spoke_groups[1].gw : {
        public_site_ip  = t.public_site_ip
        private_cato_ip = t.cato
        private_site_ip = t.site
        psk             = var.cato_ipsec_psk
        last_mile_bw    = { downstream = 100, upstream = 100 }
      }]
    } : null
  }
}

# One Cato BGP peer per tunnel of the spoke (peer_ip = Aviatrix side). Default metric.
resource "cato_bgp_peer" "spoke" {
  for_each = {
    for p in flatten([
      for gi, g in local.spoke_groups : [
        for idx, t in g.gw : { key = "${gi == 0 ? "primary" : "secondary"}-${idx}", ip = t.site }
      ]
    ]) : p.key => p.ip
  }

  site_id        = cato_ipsec_site.myapp2.id
  name           = "avx-myapp2-${each.key}"
  cato_asn       = var.cato_asn
  peer_asn       = 65012
  peer_ip        = each.value
  default_action = "ACCEPT"
  metric         = 100

  advertise_all_routes    = true
  advertise_default_route = false

  lifecycle {
    ignore_changes = [bfd_settings, md5_auth_key, summary_route]
  }
}

# ------------------------------------------------------------ Aviatrix side
# One connection per PoP (both gateways of the device = 2 tunnels). The backup PoP's connection
# carries an AS-path prepend; the primary PoP's does not.
resource "aviatrix_spoke_external_device_conn" "cato" {
  for_each = { for gi, g in local.spoke_groups : tostring(gi) => g }

  vpc_id            = local.spoke.vpc_id
  gw_name           = local.spoke.gw_name
  connection_name   = "Cato-MyApp2-pop${tonumber(each.key) + 1}"
  connection_type   = "bgp"
  tunnel_protocol   = "IPSEC"
  enable_ikev2      = true
  bgp_local_as_num  = "65012"
  bgp_remote_as_num = tostring(var.cato_asn)

  remote_gateway_ip  = each.value.pop
  local_tunnel_cidr  = join(",", [for t in each.value.gw : "${t.site}/30"])
  remote_tunnel_cidr = join(",", [for t in each.value.gw : "${t.cato}/30"])
  pre_shared_key     = var.cato_ipsec_psk
  ha_enabled         = false

  prepend_as_path = tonumber(each.key) > 0 ? (length(var.spoke_backup_prepend) > 0 ? var.spoke_backup_prepend : null) : (length(var.spoke_primary_prepend) > 0 ? var.spoke_primary_prepend : null)

  depends_on = [cato_ipsec_site.myapp2]
}

resource "aviatrix_transit_external_device_conn" "cato" {
  for_each = { for gi, g in local.transit_groups : tostring(gi) => g }

  vpc_id            = data.tfe_outputs.dataplane.values.transit_we.transit_gateway.vpc_id
  gw_name           = data.tfe_outputs.dataplane.values.transit_we.transit_gateway.gw_name
  connection_name   = "Cato-pop${tonumber(each.key) + 1}"
  connection_type   = "bgp"
  tunnel_protocol   = "IPSEC"
  enable_ikev2      = true
  bgp_local_as_num  = "65007"
  bgp_remote_as_num = tostring(var.cato_asn)

  remote_gateway_ip  = each.value.pop
  local_tunnel_cidr  = join(",", [for t in each.value.gw : "${t.site}/30"])
  remote_tunnel_cidr = join(",", [for t in each.value.gw : "${t.cato}/30"])
  pre_shared_key     = var.cato_ipsec_psk
  ha_enabled         = false

  prepend_as_path = tonumber(each.key) > 0 ? (length(var.transit_backup_prepend) > 0 ? var.transit_backup_prepend : null) : (length(var.transit_primary_prepend) > 0 ? var.transit_primary_prepend : null)

  depends_on = [cato_ipsec_site.spoke]
}

output "cato_site_id" {
  value = cato_ipsec_site.myapp2.id
}
