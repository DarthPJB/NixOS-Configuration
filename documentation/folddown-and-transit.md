# Fold-Down and Transit — Seed Doctrine

**Type:** Active operational doctrine (companion to LDR-001 D-13, D-14 and D-15)
**Date:** 2026-11-28
**Status:** ACTIVE — minimal-scenario (D-14) and monitoring/black-box (D-15) amendments; decommissioning proceeds on a dedicated branch
**Frozen reference:** `jb/phase-C` @ `a555af0` (last known good; merged to `main` with the D-13 documentation commit)
**Decommission branch:** `folddown/decommission` (created from the merged `main`)

> **Rule:** No decommissioning action may precede preservation of the data and
> keys it depends on. The frozen revision remains the rebuild blueprint; no
> machine, topology file, or golden is deleted from it.

---

## 1. Objective

Fold the homelab down to the **minimal seed required for transit**, with the
least recurring cash burn, while retaining the ability to re-raise the fleet at
a new site. The seed is data, keys, source, and boot media first. The live
minimum is the four-system set (§3.1); heavy compute is on demand on `LINDA`.

## 2. Rulings (user, 2026-11-28)

| ID | Ruling |
|---|---|
| D-13.1 | **Nextcloud data is archived.** The service is not the target; the data is. |
| D-13.2 | **`local-nas` holds the duplicate archive.** Backblaze B2 remains as the offsite copy — it is **paid up** and is not to be cancelled in this phase. |
| D-13.3 | **Remote cache and runners are late termination** — at least a one-month horizon from 2026-11-28. |
| D-13.4 | **Seed pair:** `local-nas` (onsite) and `remote-worker` (offsite), or equivalent deployment criteria. **Amended by D-13.12/D-14/D-15:** the local web gateway is `pillar-of-autum` paired with `remote-worker`; `local-nas` remains storage/forge (monitoring moves to pillar) and becomes the data/telemetry black box. |
| D-13.5 | **Final local shutdown (initial ruling, amended by D-13.10–D-13.13):** `LINDA`, `terminal-nx-01`, `terminal-zero`, `cortex-alpha`. `alpha-one` is already offline. **`LINDA`, `terminal-zero`, and `cortex-alpha` are retained as the minimal set; `terminal-nx-01` remains a release candidate.** |
| D-13.6 | **Fallback computing:** `terminal-zero` is adapted to fallback computing, **or** `display-1` is upgraded. **Amended: both are retained in the minimal set — `terminal-zero` as the operator fallback, `display-1` as the minimal display/console.** |
| D-13.7 | **Client sites:** contractual status awaited; no termination until advisory is complete. |
| D-13.8 | **`hyperhyper` remains viable for the near future.** |
| D-13.9 | **Documentation first; then merge `jb/phase-C`; then decommission on a new branch.** |
| D-13.10 | **Worst-case minimal set:** `pillar-of-autum` + `display-1` + `cortex-alpha` + `terminal-zero`. These four must be prepared to run the minimal scenario. |
| D-13.11 | **Heavy processing moves to `LINDA`:** all inference and other heavy compute; LINDA is the primary compute host and **last-stand primary virtualiser**, and is retained. |
| D-13.12 | **`pillar-of-autum` subsumes all non-inference roles** and becomes the **primary local web gateway**, paired with `remote-worker`; later one may subsume the other (§7 O-10). |
| D-13.13 | **`cortex-alpha` remains the local LAN gateway router**; a **mobile-data WAN** fallback may be required in the worst case. |
| D-13.14 | **Low-power / low-bandwidth operation** is a design requirement for the local systems, not an afterthought. |
| D-15 | **Monitoring reroute and local-nas black box (2026-11-28).** Prometheus/Grafana move off `local-nas` to **`pillar-of-autum`** (recommended; `remote-builder` only as a temporary fallback). After backup integrity is verified, `local-nas` is **mothballed as a black box of data and telemetry** — powered down, disks/arrays retained, not wiped or repurposed. Measured 2026-11-28: `/var/lib/prometheus2/data` is **2.4 GiB** (23 blocks; WAL 209 MiB) on local-nas root ext4, plus 103 MiB Grafana state. |
| D-16 | **Telemetry copy to pillar (2026-11-28).** Once the pillar Prometheus instance is stood up, **stop the local-nas Prometheus, copy `/var/lib/prometheus2/data` (2.4 GiB, 23 blocks) to pillar, restore ownership, and start pillar Prometheus against the copied data**; verify block count and historical queries. Copy the 103 MiB Grafana state if continuity is wanted (dashboards themselves regenerate from Nix). The source remains on `local-nas` until the copy is verified. **LiteLLM’s PostgreSQL `litellm` database must also migrate off `local-nas` before the black box is sealed.** |

## 3. Target shape

### 3.1 Worst-case minimal set

```
                         (offsite)                         (onsite)
   clients ──TLS──▶  remote-worker  ◀── WireGuard ──▶  cortex-alpha
                     public web,                        LAN router/NAT,
                     ACME, client sites                 DHCP/DNS, WG hub
                          ▲                                 │
                          │ pair                            │
                     pillar-of-autum ◀──────────────────────┘
                     local web gateway, TLS/ACME,
                     LiteLLM control, Open-WebUI,
                     Prometheus :9090 / Grafana :3101
                          │
                ┌─────────┴─────────┐
          display-1             terminal-zero
          minimal display       operator fallback

   LINDA (on demand): inference, heavy compute, last-stand virtualiser, data/VM estate
   local-nas: data/telemetry black box (powered down after verification)
   B2 (paid up): offsite archive
```

The four-system minimum is **`pillar-of-autum` + `display-1` + `cortex-alpha` +
`terminal-zero`**. `LINDA` is brought up for heavy processing and virtualisation;
`pillar-of-autum` // `remote-worker` are the live pair, while `local-nas` is the
data/telemetry black box.

### 3.2 Role map

| Role | Minimal host | Notes |
|---|---|---|
| WAN router / NAT / firewall | `cortex-alpha` | mobile-data fallback required |
| DHCP / DNS (dnsmasq) | `cortex-alpha` | local cache; low TTL |
| WireGuard hub (`wireg0`, UDP 2108) | `cortex-alpha` | low-bandwidth operation |
| Local web gateway / TLS / ACME | `pillar-of-autum` | paired with `remote-worker` |
| LiteLLM control plane (`:8080`) | `pillar-of-autum` | **not inference** — backends on LINDA |
| Open-WebUI (`:8081`) | `pillar-of-autum` | local UI |
| Agent surface (zeroclaw) | `pillar-of-autum` or retired | harden before moving |
| Inference / heavy compute | `LINDA` | on demand; primary compute |
| Last-stand virtualisation | `LINDA` | libvirt / Windows VM estate |
| Storage / archive | `LINDA` (last stand) / `local-nas` (optional) / B2 | duplicate before any power-down |
| Monitoring (Prometheus/Grafana) | **`pillar-of-autum`** | port 9090 (LiteLLM owns 8080); retention cap |
| Data/telemetry black box | `local-nas` | powered down after Gate 0; disks retained |
| Operator fallback / console | `terminal-zero` | low power |
| Minimal display / kiosk | `display-1` | low power |
| Public web / client sites | `remote-worker` | pair; contractual scope |

Pillar does **not** subsume bulk storage or ZFS roles — its 16 GB envelope and
single-disk layout cannot hold the archive. “All roles excluding inference”
means the service/gateway surface, not `local-nas`’s storage, MinIO, or forge
data. Monitoring is a service role and does move to pillar; `local-nas` keeps
only its historical telemetry as a powered-down black box.

### 3.3 Cortex-alpha remains the LAN gateway

`cortex-alpha` is not being retired; it keeps the LAN gateway, DHCP/DNS, and
WireGuard hub roles. The worst case adds a **mobile-data WAN path** (USB
tether / 4G-5G modem) and low-bandwidth operation:

| Role | Host | Worst-case requirement |
|---|---|---|
| WAN NAT / firewall | `cortex-alpha` | fail over to USB tether / mobile modem |
| DHCP / DNS | `cortex-alpha` | local cache; low TTL; no external dependency |
| WireGuard hub | `cortex-alpha` | survive high-latency, low-bandwidth links |
| ACME DNS-01 | `cortex-alpha` / `remote-worker` | defer renewals if offline; keep valid certs |
| LDAP | `cortex-alpha` | optional; local-nas if forge retained |
| nginx vhosts | `cortex-alpha` / `pillar-of-autum` | local ingress only |

### 3.4 LINDA is retained as primary compute

LINDA is no longer a shutdown target. It is the primary compute host, the
last-stand virtualiser, and the inference host. Its data is protected, not
vacated:

| Dataset | Used | Disposition |
|---|---|---|
| `bulk-storage/88-FS-V3` | 1.17 TB | keep; duplicate to `local-nas` / cold disk |
| `speed-storage/var-lib-libvirt` | 0.24 TB | keep for last-stand virtualisation; archive to B2 |
| LINDA home / documents / photos | (subset) | triage; keep; duplicate irreplaceable |
| Inference models | (current) | keep on LINDA; start on demand |
| `speed-storage/nix` | 0.50 TB | prune under low-power mode |
| `speed-storage/steam-library-win` | 1.66 TB | prune under low-power mode |

Capacity remains a concern: `local-nas` has ~3.67 TB free on `bulk-storage` and
~1.65 TB free on `archive`; LINDA’s pools are ~95% allocated, so the low-power
mode must prune `/nix` and Steam before adding copies.

## 4. Service migration matrix

| Service | Current host | Target | Status / gate |
|---|---|---|---|
| Nextcloud (data) | `remote-worker` + B2 | archive on `local-nas`; B2 copy retained | **Gate 0** — export + verify before disabling |
| Nextcloud (service) | `remote-worker` | retire, or read-only archive UI | O-3 |
| LiteLLM gateway (control plane) | `alpha-three` | **`pillar-of-autum`** | Gate 2 — move with Open-WebUI |
| Open-WebUI | `alpha-three` | **`pillar-of-autum`** | Gate 2 — co-located with LiteLLM |
| **LiteLLM database** (PostgreSQL `litellm`) | `local-nas` | **`pillar-of-autum`** — new Postgres | Gate 2 — must precede black box |
| **Prometheus TSDB history** | `local-nas` | **copy to pillar** after instance is up | Gate 1 — D-16 |
| zeroclaw / agent surface | `alpha-three` | `pillar-of-autum` **only after hardening**, else retire | O-5 |
| Inference / heavy compute | `LINDA`, `cluster-box`, `pillar-of-autum` | **`LINDA` primary**; pillar local Ollama manual/optional | D-13.11 |
| Windows VM estate | `LINDA` | **retain** for last-stand virtualisation; B2 archive | D-13.11 |
| MinIO / backup buckets | `local-nas` | preserve; power down with the black box | Gate 0 |
| Gitea + LDAP | `local-nas` + `cortex-alpha` | migrate before mothball, or retire | O-4 |
| **Prometheus / Grafana** | `local-nas` | **`pillar-of-autum`** — port 9090, retention cap | **Gate 1** |
| **Local-nas data/telemetry** | `local-nas` | **black box** — power down after verification | **Gate 2** |
| Public web / client sites | `remote-worker` | stays pending advisory | D-13.7 |
| ACME / TLS | `alpha-three` / `remote-worker` / `cortex-alpha` | `remote-worker` edge + `pillar-of-autum` local | Gate 2 |
| DNS / DHCP / WG hub | `cortex-alpha` | **stays**; mobile-data WAN fallback | D-13.13 |
| Cache + CI runners | `remote-builder` | late termination ≥ 1 month | D-13.3 |
| Game server backups | `gaming-host-1` → MinIO/B2 | verify B2 copy; pull final local copy | Gate 0 |
| Print controller | `print-controller` | off in minimal mode | O-5 |

## 5. Seed manifest

| Artifact | Requirement | Verification |
|---|---|---|
| Source | `git bundle --all` + `flake.lock` + `goldens/`; tag `last-known-good-2026-11-28` | clone bundle in `/tmp`; `git fsck` |
| Keys | secrix ciphertext + John88 master key + host/WG keys, two offline copies | decrypt a sample secrix file on an authorised host |
| Data | one verified copy on `LINDA` and/or `local-nas`; one offsite (B2, paid up) or cold disk | `rclone check`; checksum manifest |
| Boot media | `x86-bootstrap`, `arm-bootstrap`, NixOS ISO, optional `nix copy --to file://` closure | boot in a VM / spare disk |
| Rebuild proof | restore drill: bundle → secrets → `nixos-install` → topology edit → ACME | completed once before transit |

## 6. Decommission order

1. **Gate 0 — preserve and verify.** Tag/bundle repo; verify key custody; export
   Nextcloud and MinIO/B2 archives; verify backup integrity with `rclone check`
   and checksum manifests; pull `gaming-host-1` final backups; inventory the
   local-nas telemetry (Prometheus TSDB, Grafana DB). Stop uploads only after
   verification.
2. **Gate 1 — minimal set and monitoring.** Prepare `cortex-alpha` (LAN router,
   DHCP/DNS/WG, mobile-data WAN fallback), `pillar-of-autum` (web gateway,
   LiteLLM control, Open-WebUI, **Prometheus/Grafana on port 9090/3101**),
   `display-1` (minimal display), and `terminal-zero` (operator fallback).
   Stand up pillar Prometheus, then **copy the 2.4 GiB local-nas TSDB to it**
   (D-16), restore ownership, and verify historical queries. Validate with
   LINDA and `local-nas` powered off.
3. **Gate 2 — compute and database consolidation.** Move inference and heavy
   processing to `LINDA`; move LiteLLM/Open-WebUI to `pillar-of-autum`; migrate
   the PostgreSQL `litellm` database off `local-nas`; release `alpha-three`
   after cutover; keep LINDA’s VM estate for last-stand virtualisation.
4. **Gate 3 — local-nas black box.** After Gate 0 verification, Gate 1
   monitoring cutover, and Gate 2 database migration, power down `local-nas`;
   retain its disks/arrays as a black box of data and telemetry; do not wipe or
   repurpose. Resolve O-4 first if Gitea/LDAP must survive.
5. **Gate 4 — pair.** Establish `pillar-of-autum` // `remote-worker` ingress;
   decide whether pillar or remote-worker subsumes the other (O-10).
6. **Gate 5 — late terminations.** `remote-builder` at the end of the one-month
   window; `gaming-host-1` after backups; `alpha-one` mothball/release;
   `terminal-nx-01` release after data preservation.
7. **Gate 6 — clean.** Remove stale DDNS records; revoke keys/tokens; wipe
   disks before disposal; record the final seed manifest.

## 7. Open decisions

| ID | Decision | Blocks |
|---|---|---|
| O-1 | **Mobile-data WAN path** for `cortex-alpha`: USB tether vs 4G/5G modem vs phone hotspot; carrier/data budget | worst-case LAN connectivity |
| O-2 | **Resolved by D-13.10/D-13.6:** both `terminal-zero` (operator fallback) and `display-1` (minimal display) are retained. Role split still to be detailed. | — |
| O-3 | Nextcloud: retire entirely or expose a read-only archive | Nextcloud service retirement |
| O-4 | Gitea/LDAP: migrate off `local-nas` or retire with the forge | local-nas mothball |
| O-5 | Disposition of `alpha-three`, `terminal-nx-01`, `print-controller`, Pi estate; **`pillar-of-autum` is retained** | physical fold-down |
| O-6 | Client-site contractual advisory | `remote-worker` scope |
| O-7 | Data retention / destruction schedule | Gate 5 |
| O-8 | Keep `remote-builder` beyond one month or go fully dark | late termination |
| O-9 | **Low-power / low-bandwidth budgets:** power ceiling, monthly data cap, acceptable model sizes, sync windows | minimal-mode validation |
| O-10 | **Pillar ↔ remote-worker subsumption direction** and timing | Gate 4 |
| O-11 | Whether `zeroclaw` is retired or hardened and moved to pillar | Gate 2 |
| O-12 | **Monitoring target and retention:** pillar (recommended) vs remote-builder; Prometheus port 9090; retention/size cap; scrape-interval reduction | Gate 1 |
| O-13 | **Resolved by D-16:** copy the TSDB to pillar; Grafana state copy optional (103 MiB) | — |
| O-14 | **LiteLLM database:** new PostgreSQL on pillar vs SQLite vs another host; dump/restore window | Gate 2 |

## 8. Guardrails

- Frozen revision is the rebuild blueprint: **do not delete** machines,
  topology, or goldens from it.
- B2 is paid up and is the offsite copy; **do not cancel** in this phase.
- No golden regeneration for decommissioning; changes that alter evaluation
  are intentional and get user-authorised goldens on the decommission branch.
- No `nix flake update`; no deploys from the frozen branch.
- Revoke credentials after every host retirement; wipe disks before disposal —
  **except `local-nas`**, which is retained intact as the data/telemetry black
  box. Do not wipe, repurpose, or re-import its pools without a user ruling.

### 8.1 Low-power / low-bandwidth rules

- **LINDA is on-demand.** Do not autostart Ollama, model loads, or heavy VMs.
  Start compute for a job, then release it.
- **Pillar is the gateway, not an inference node.** Keep LiteLLM/Open-WebUI
  small; leave pillar’s Ollama manual and single-model.
- **Cortex survives degraded WAN.** Mobile-data fallback, local DNS cache, low
  TTLs, deferred ACME renewals, and no WAN-dependent boot path.
- **Disable or slow the background load:** rclone syncs, Prometheus scrape
  frequency, Grafana, CI runners, print services, ARM builds, model pulls.
- **Monitoring lives on pillar, not local-nas.** Use Prometheus `:9090` (not
  LiteLLM’s `:8080`), a retention/size cap, and a reduced scrape set; keep the
  old TSDB on the local-nas black box.
- **No large transfers in the minimal window.** Stage updates and archives
  deliberately; compress; respect the data cap (O-9).
- **Power discipline:** CPU governor/power profile, idle disk spin-down, unused
  radios/GPU off, display blanking, no always-on monitors.
- **Local console first:** `display-1` and `terminal-zero` must provide a usable
  console without the LAN or WAN.
