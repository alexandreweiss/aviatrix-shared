# BGP peers of the Cato transit site (228022), imported earlier. One per transit tunnel, default
# metric (100). Only the peers of the PoPs in var.transit_pop_ips exist; the others are removed.

locals {
  transit_bgp_peer_names = [
    ["avx-primary-cato-pri-2", "avx-sec-cato-sec-2"], # PoP 1: transit GW, transit HA GW (existing names)
    ["avx-primary-cato-pri", "avx-sec-cato-sec"],     # PoP 2
  ]
  transit_bgp_peers = {
    for p in flatten([
      for gi, g in local.transit_groups : [
        for idx, t in g.gw : {
          key  = "pop${gi + 1}-${idx == 0 ? "gw" : "hagw"}"
          ip   = t.site
          name = local.transit_bgp_peer_names[gi][idx]
        }
      ]
    ]) : p.key => p
  }
}

# The transit Cato site was replaced (see SESSION2.md), so the old peers (ids 30948, 30949...) no longer exist
# in Cato. Dropped from state without calling the API; new resource name below.
removed {
  from = cato_bgp_peer.transit
  lifecycle {
    destroy = false
  }
}

resource "cato_bgp_peer" "transit_peer" {
  for_each = local.transit_bgp_peers

  site_id                 = cato_ipsec_site.spoke.id
  name                    = each.value.name
  cato_asn                = var.cato_asn
  peer_asn                = 65007
  peer_ip                 = each.value.ip
  default_action          = "ACCEPT"
  metric                  = 100
  hold_time               = 60
  keepalive_interval      = 20
  advertise_all_routes    = true
  advertise_default_route = false

  lifecycle {
    ignore_changes = [bfd_settings, md5_auth_key, summary_route]
  }
}
