# Session 2: spoke and transit on different Cato PoPs

Session 1 ([REPORT.md](REPORT.md)) is unchanged. This file records the second series of tests, run on
2026-12-01 with a new design assumption.

## Summary and recommended configuration (2026-12-03)

**Config that works:** transit and spoke on different PoPs, both gateways of each connected to both of their PoPs,
one Aviatrix connection per PoP, **AS-path prepend (3x own AS) on the backup PoP only**, Cato BGP metrics untouched (100).

| Device | Primary PoP (no prepend) | Backup PoP (3x prepend) |
|---|---|---|
| Transit (AS 65007) | Singapore 113.30.135.85 | Dubai 140.82.197.201 |
| MyApp2 spoke (AS 65012) | Mumbai 113.30.136.81 | Chennai 113.30.132.26 |

| Test | Result |
|---|---|
| Backup-only prepend (F, J) or no prepend (G) | all probes pass, incl. ICMP to the gateways' own IPs |
| **Prepend on the primary PoP (H, I)** | **ICMP to the transit gateway IPs fails 100% from MyApp2** |
| Transit on New Delhi (C, D) | about 50% loss, BGP flapping on Cato's side; not a prepend effect |

Rule: never prepend the primary PoP; prepend only the backup. Short samples only (about 8 minutes each); a soak and a
failover test are listed at the end of this file. Details of each sample below.

## Design assumption (from the lab owner)

- The MyApp2 spoke and the transit **never connect to the same Cato PoP**.
- Each device connects with both of its gateways (primary and HA), one connection per PoP, and the
  spoke can use two PoPs.
- **AS-path prepend on the Aviatrix side** is used to prefer one PoP; **no Cato metric changes** (all
  Cato BGP peers stay at the default 100).
- Goal: symmetric routing, without the failures seen in session 1.

## What was built

The Cato account allowed only **3 allocated public IPs** (license). Two of the original IPs were both in
Mumbai (the "two PoPs" of session 1 were two IPs of one PoP, see the correction in REPORT.md). Four
distinct PoPs would have needed 4 IPs, so the design was run with 3:

| Device | Cato public IP | PoP | Role | Aviatrix connection |
|---|---|---|---|---|
| MyApp2 spoke | 113.30.136.81 | Mumbai | primary | `Cato-MyApp2-pop1` (2 tunnels: spoke GW and HA GW) |
| MyApp2 spoke | 113.30.132.26 | Chennai (new) | backup | `Cato-MyApp2-pop2` (2 tunnels, optional 3x prepend of AS 65012) |
| Transit | 202.75.240.138 | New Delhi (new) | only PoP | `Cato-pop1` (2 tunnels: transit GW and HA GW) |

- Spoke and transit never share a PoP. The transit has a single PoP (no second IP available), so the
  "two PoPs for the transit" part of the design is **not yet tested**; it needs a 4th Cato public IP.
- Mumbai `113.30.136.22` was released and the New Delhi and Chennai IPs were allocated through the Cato API
  (the Terraform provider can only read allocated IPs).
- The Cato transit site was replaced (new id 231579; the provider could not drop the old second tunnel
  group). The 4 transit BGP peers are now 2, all at metric 100 (`transit_bgp_peers.tf`).
- Terraform: `main.tf` takes the PoP lists from `spoke_pop_ips` and `transit_pop_ips`; the prepend of
  every backup PoP comes from `spoke_backup_prepend` and `transit_backup_prepend`. A second transit IP
  added to `transit_pop_ips` creates the second PoP with its prepended connection.

## Findings

1. **A freshly allocated Cato IP did not answer IPsec (IKE) for about 20 minutes**, although it answered
   ping. Chennai started about 13:12 UTC and New Delhi at 13:17 UTC (allocated about 12:56 UTC and 12:58 UTC); the
   Mumbai IP, allocated long before, worked at once. Plan for this when adding IPs.
2. **All probes pass in the session 2 design.** Tests use the same 13 Gatus sources as session 1
   (6 in MyApp2 probing the transit gateways' own addresses and the MyApp1 VM, 7 in MyApp1 probing the
   MyApp2 gateways and VM), last 50 checks per probe (about 8 minutes):

| Sample | Prepend on Chennai | Transit group | Spoke group | Window (UTC) |
|---|---|---|---|---|
| A | 3x AS 65012 | **600/600** | **2300/2300** | 13:50:21 to 13:58:39 |
| B (control) | none | **600/600** | **2300/2300** | 14:03:53 to 14:12:13 |

   The sources that failed in session 1 (m2src1 and m2src6 to 10.10.0.36, and every source to
   10.10.0.52) pass in both samples.
3. **The prepend made no visible difference here.** Both samples are clean. On the BGP side the
   prepend only changes what the spoke advertises to the Chennai peer (`65012 65012 65012` in sample A,
   empty in B). The spoke prefers the Mumbai path for the transit's prefix in both cases: Cato itself
   adds an extra AS (`65111 65111 65007` via Chennai against `65111 65007` via Mumbai), as in
   session 1. The transit sees the spoke's prefix as `65111` (Cato re-originates it, our AS is not visible).
   Which PoP Cato uses to deliver traffic to the spoke was not observed.

4. **Pings started from the gateways pass too.** The transit gateway and its HA gateway each pinged the
   7 MyApp2 VMs, and the MyApp2 spoke gateway and its HA gateway each pinged the 7 MyApp1 VMs
   (28 runs of 5 pings, 400-byte payload): **0% loss in all of them**, round trip 55 to 57 ms. TTLs vary
   between targets (61, 62, 63), which shows the flows take different paths. In session 1 this direction was
   inconsistent (the transit HA gateway could not reach some MyApp2 VMs the primary could).

## What this does and does not show

- With the transit on its own single PoP (New Delhi) and the spoke on two other PoPs, the failure of
  session 1 does not appear, with or without prepend.
- It does **not** answer the original question (can an Aviatrix-side prepend replace the Cato metric
  when the transit is on **two** PoPs): the transit had only one PoP.
- Single run per sample, about 8 minutes each; ICMP and TCP connects only.

## Next test (needs a 4th Cato public IP)

Add a second transit IP in another PoP (for example Dubai2) to `transit_pop_ips`, then run:
1. transit on two PoPs with the backup connection prepended (`transit_backup_prepend`), Cato metrics at 100;
2. the same without prepend (control);
3. optionally the Cato metric on the backup peers, as the reference that worked in session 1.

## Raw data (test host, not in the repo)

`~/cato-ping/s2_sampleA_prepend.json`, `~/cato-ping/s2_sampleB_noprepend.json`, `~/cato-ping/events.log`.

## Gateway ping sweep and teardown (2026-12-01)

14 Gatus VMs (7 MyApp1, 7 MyApp2) x 5 gateway IPs (10.10.0.36, 10.10.0.52, 10.10.4.4, 10.10.6.4, 10.10.6.68),
20 pings each: 0% loss on all 70 pairs; WSL host also 20/20 to each. No failure reproduced with
spoke on Mumbai+Chennai and transit on New Delhi only. Transit on two distinct PoPs still untested (needs a 4th Cato IP).
Gatus fleet (14 sources + dashboard + original Gatus VM) destroyed afterwards (`enable_gatus_fleet=false`).

## Diagram: session 2 design (4 Cato IPs, 4 PoPs)

Solid = design under test; the Singapore leg is the 4th IP, tested 08:34 to 09:13 UTC and then removed.

```mermaid
flowchart LR
  subgraph T["Aviatrix transit, AS 65007 (10.10.0.0/23)"]
    direction TB
    TG["Transit GW 10.10.0.36"]
    TH["Transit HA GW 10.10.0.52"]
  end
  subgraph C["Cato Cloud, AS 65111 (backbone between sites)"]
    direction TB
    subgraph CT["Cato site: transit (231756)"]
      ND["New Delhi 202.75.240.138<br/>primary"]
      SG["Singapore 113.30.135.85<br/>backup, prepend 3x 65007"]
    end
    subgraph CS["Cato site: MyApp2 spoke (229555)"]
      MU["Mumbai 113.30.136.81<br/>primary"]
      CH["Chennai 113.30.132.26<br/>backup, prepend 3x 65012"]
    end
    CT <== backbone ==> CS
  end
  subgraph S["Aviatrix MyApp2 spoke, AS 65012 (10.10.6.0/23)"]
    direction TB
    SGW["Spoke GW 10.10.6.4"]
    SHA["Spoke HA GW 10.10.6.68"]
  end
  A1["MyApp1 spoke 10.10.4.0/23<br/>(attached to transit)"]
  A1 --- TG
  A1 --- TH
  TG -- "Cato-pop1" --- ND
  TH -- "Cato-pop1" --- ND
  TG -. "Cato-pop2" .- SG
  TH -. "Cato-pop2" .- SG
  SGW -- "Cato-MyApp2-pop1" --- MU
  SHA -- "Cato-MyApp2-pop1" --- MU
  SGW -. "Cato-MyApp2-pop2" .- CH
  SHA -. "Cato-MyApp2-pop2" .- CH
```

Rules: spoke and transit never share a PoP; each Aviatrix gateway (primary + HA) has one tunnel to each
of its PoPs; one Aviatrix connection per PoP so prepend can differ; Cato BGP metric stays 100 everywhere.

## Result with the transit on 2 PoPs (sample C, 2026-12-02)

08:44 to 08:55 UTC: transit group 197/600, spoke group 1083/2300; about 50% loss on every probe, including the
MyApp2 spoke gateway IPs (not the per-source pattern of session 1). The BGP sessions to New Delhi (192.168.20.2,
.6) repeatedly dropped ("Notification received (Hold Timer Expired)", 8 received, 4 drops); Singapore sessions
stayed up. Cause not determined. Singapore leg removed at 09:13 UTC to test New Delhi alone again.

## Follow-up tests (2026-12-02)

| Sample | Transit PoP(s) | Spoke PoPs | Window (UTC) | Transit group | Spoke group |
|---|---|---|---|---|---|
| C | New Delhi + Singapore, 3x prepend on Singapore | Mumbai + Chennai, 3x prepend on Chennai | 08:44 to 08:55 | 197/600 | 1083/2300 |
| D | New Delhi only | same | 09:16 to 09:26 | 135/398 | 965/2000 |
| (rebuilt transit site as a fresh single group, 09:32; still flapping at 09:40) | New Delhi only | same | n/a | n/a | n/a |
| E | **Singapore only** (fresh site 231786) | same | 10:16 to 10:25 | **600/600** | **2300/2300** |

- In C and D about 50% of all probes failed, including the MyApp2 spoke gateway IPs. The transit BGP sessions to
  New Delhi kept resetting with "Notification received (Hold Timer Expired)" from Cato (18 on the HA gateway),
  while the IPsec tunnels showed Up. The Singapore sessions in C stayed up 35+ minutes.
- Rebuilding the transit site with a single New Delhi group did not stop the flapping, so the leftover Singapore
  tunnel group is not the cause. Moving the transit to Singapore only: clean.
- Reading: New Delhi (202.75.240.138) was unstable on this day; not proven why (not tied to prepend, to the second
  transit PoP, or to the site layout). A Cato support case with the timestamps is the next step for that.
- Not yet tested: transit on Singapore + Dubai or another pair of stable PoPs, with prepend, to answer the original
  "transit on two distinct PoPs" question.

## Sample F: transit on two distinct PoPs with prepend (2026-12-02)

New Delhi released; Dubai `140.82.197.201` (id 57188) allocated 10:28 UTC. Transit: Singapore (primary,
`Cato-pop1`) + Dubai (backup, `Cato-pop2`, 3x 65007 prepend). Spoke: Mumbai + Chennai (3x 65012 on Chennai).
Cato BGP metrics all 100. All 4 transit BGP sessions Established from 10:31 UTC, no resets by 10:47.

| Sample | Window (UTC) | Transit group | Spoke group |
|---|---|---|---|
| F | 10:37:56 to 10:46:14 | **600/600** | **2300/2300** |

Routes: transit sees 10.10.6.0/23 as `65111` via the primary PoP peer and `65111 65111` via the backup PoP peer;
spoke sees 10.10.0.0/23 as `65111 65007` via Mumbai and `65111 65111 65007` via Chennai (Cato adds the extra AS
itself; our prepend is not visible in Cato's re-originated routes). This is the design the lab owner asked for
(distinct PoPs for spoke and transit, HA on both sides, prepend, no metric change) and it passes.
Not done: a no-prepend control with this design; a longer soak; failover while pinging.

## Samples G and H: no prepend, then prepend on the primary PoP (2026-12-02)

Design as in F (transit Singapore primary + Dubai backup, spoke Mumbai primary + Chennai backup). New variables
`spoke_primary_prepend` / `transit_primary_prepend` prepend the connection to the FIRST PoP.

| Sample | Prepend | Window (UTC) | Transit group | Spoke group |
|---|---|---|---|---|
| F | 3x on backup PoP (both sides) | 10:37:56 to 10:46:14 | 600/600 | 2300/2300 |
| G | none | 10:51:48 to 11:00:08 | 600/600 | 2300/2300 |
| **H** | **3x on primary PoP (both sides), none on backup** | 11:02:00 to 11:04:48 | **0/200** | 772/772 |

- H reproduces the customer symptom: **ICMP from MyApp2 to the transit gateways' own IPs (10.10.0.36 and .52) fails
  100% from all 6 sources, while everything else passes** (MyApp1 VM ICMP/TCP, MyApp2 gateways and VM from MyApp1).
- With H the BGP tables on the transit and spoke gateways did not change (Cato does not re-advertise our prepended
  path; the best path on each side is still the same peer). So Cato's inbound choice (which PoP it delivers to) can
  differ from the PoP our gateways answer on: this is the asymmetry the prepend was meant to avoid.
- Hypothesis, not proven: prepending the transit's primary makes Cato deliver traffic for 10.10.0.0/23 via the
  other PoP, while the transit gateway keeps answering via its own best path; traffic that the gateway itself
  terminates (ICMP to its own IP) fails, traffic merely forwarded through it does not.

## Samples I and J (2026-12-03)

- I (prepend on the transit primary only, 18:00 to 18:03 UTC): transit gateway IPs 0/254 from MyApp2. The MyApp2 test
  VM (10.10.6.132) also failed 0/298, **but that VM was deallocated at the time** (it was found stopped afterwards),
  so those VM failures are not evidence of a wider break. Only the transit gateway IP failure is valid.
- J (prepend 3x on the backup PoP only, both sides, `*_primary_prepend` empty): transit gateway IPs and the MyApp2
  gateway IPs pass (210/210 transit group; VM probes excluded while it was stopped). **This is the recommended
  config**: transit Singapore (primary) + Dubai (backup, 3x 65007), spoke Mumbai (primary) + Chennai (backup,
  3x 65012), Cato metrics left at 100.

## Failover test with the failing config (2026-12-03)

Prepend 3x on the transit primary PoP (Singapore) only, none on the backup (the sample H/I failure config), applied
19:26 UTC. Before failover (19:27:30 to 19:28:39): transit gateway IPs 0/82 from MyApp2, everything else 320/320.
At 19:29 the primary transit gateway (`azr-ci-transit-avx`) was deallocated to force a failover to the HA gateway.
After 4 minutes (19:32:00 to 19:33:31): transit gateway IPs still **0/109** (the HA gateway 10.10.0.52 included,
0/55), MyApp1 VM, MyApp2 VM and both MyApp2 gateways **425/425**.
**The failover did not clear the failure**, and traffic through the transit to the MyApp2 VM kept working:
the failure is tied to the primary-PoP prepend, not to which transit gateway is active.
Not collected: packet captures, Aviatrix BGP state after the failover (MCP session had expired).

Second failover (2026-12-03, 19:44 UTC): primary transit gateway started again, the HA transit gateway deallocated,
failing config (primary-PoP prepend) still on. 19:46:30 to 19:48:30: transit gateway IPs **0/143** again (both gateway
IPs), everything else 546/554 (isolated single misses during the switch). So the failure does not depend on which
transit gateway is active, in either direction; only removing the primary-PoP prepend cleared it (samples F, G, J).

## Closing note (2026-12-03)

Config left in Terraform = the recommended one (prepend on the backup PoP only, both sides). Lab shut down after
the tests: Gatus fleet destroyed, gateways, controller, copilot and tf-agent deallocated. Open items: packet capture
on the transit gateways during the failure (to prove the PoP asymmetry), a 1 to 2 hour soak, and a Cato support case
for the New Delhi BGP flapping (2026-12-02, about 08:40 to 09:30 UTC, site 231756, Hold Timer Expired from Cato).
