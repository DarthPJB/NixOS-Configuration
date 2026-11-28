# Fold-Down and Transit — Seed Doctrine

**Type:** Active operational doctrine (companion to LDR-001 D-13)
**Date:** 2026-11-28
**Status:** ACTIVE — documentation merged; decommissioning proceeds on a dedicated branch
**Frozen reference:** `jb/phase-C` @ `a555af0` (last known good; merged to `main` with the D-13 documentation commit)
**Decommission branch:** `folddown/decommission` (created from the merged `main`)

> **Rule:** No decommissioning action may precede preservation of the data and
> keys it depends on. The frozen revision remains the rebuild blueprint; no
> machine, topology file, or golden is deleted from it.

---

## 1. Objective

Fold the homelab down to the **minimal seed required for transit**, with the
least recurring cash burn, while retaining the ability to re-raise the fleet at
a new site. The seed is data, keys, source, and boot media first; live compute
is optional.

## 2. Rulings (user, 2026-11-28)

| ID | Ruling |
|---|---|
| D-13.1 | **Nextcloud data is archived.** The service is not the target; the data is. |
| D-13.2 | **`local-nas` holds the duplicate archive.** Backblaze B2 remains as the offsite copy — it is **paid up** and is not to be cancelled in this phase. |
| D-13.3 | **Remote cache and runners are late termination** — at least a one-month horizon from 2026-11-28. |
| D-13.4 | **Essential services move to an onsite–offsite pair:** `local-nas` (onsite) and `remote-worker` (offsite), or equivalent deployment criteria agreed with the user. |
| D-13.5 | **Final local shutdown:** `LINDA`, `terminal-nx-01`, `terminal-zero`, `cortex-alpha`. `alpha-one` is already offline. |
| D-13.6 | **Fallback computing:** `terminal-zero` is adapted to fallback computing, **or** `display-1` is upgraded. The choice is an open decision (§7 O-2). |
| D-13.7 | **Client sites:** contractual status awaited; no termination until advisory is complete. |
| D-13.8 | **`hyperhyper` remains viable for the near future.** |
| D-13.9 | **Documentation first; then merge `jb/phase-C`; then decommission on a new branch.** |

## 3. Target shape

```
                         (offsite)                         (onsite)
   clients ──TLS──▶  remote-worker  ◀── WireGuard ──▶  local-nas
                     public web, ACME,                  ZFS storage,
                     DNS/ingress edge                   MinIO archive,
                                                        Gitea/LDAP?,
                     │                                  Prometheus/Grafana,
                     │                                  DNS/DHCP/WG hub?
                     ▼                                        │
                 Backblaze B2  ◀────── archive/offsite ────────┘
                 (paid up; retained)
```

The pair is the seed's **live core**. Everything not on it is either archived,
powered down, or late-terminated (`remote-builder`, `gaming-host-1`).

### 3.1 Cortex-alpha roles must be replaced before shutdown

`cortex-alpha` is not just a host; it is the WAN gateway and WireGuard hub.
Shutdown is gated on migrating:

| Role | Current | Target (proposed) | Gate |
|---|---|---|---|
| WAN NAT / firewall | `cortex-alpha` | ISP router, or `local-nas` as gateway (needs a second NIC / VLAN design) | **O-1** |
| DHCP / DNS (dnsmasq) | `cortex-alpha` | ISP router, or `local-nas` | O-1 |
| WireGuard hub (`wireg0`, UDP 2108) | `cortex-alpha` | `local-nas` (WAN UDP forward required) | O-1 |
| ACME DNS-01 | `cortex-alpha` + `remote-worker` | `remote-worker` | none — already capable |
| LDAP | `cortex-alpha` | `local-nas` (if Gitea retained) or retire | **O-4** |
| nginx vhosts | `cortex-alpha` | `local-nas` / `remote-worker` | O-4 |

### 3.2 LINDA data must move before shutdown

| Dataset | Used | Disposition |
|---|---|---|
| `bulk-storage/88-FS-V3` | 1.17 TB | copy to `local-nas` (primary), verify, then retain one cold copy |
| `speed-storage/var-lib-libvirt` | 0.24 TB | archive to `local-nas` + B2; Windows VM is not re-raised in this phase |
| LINDA home / documents / photos | (subset) | triage; copy irreplaceable to `local-nas` |
| `speed-storage/nix` | 0.50 TB | discard (rebuildable) |
| `speed-storage/steam-library-win` | 1.66 TB | discard (re-downloadable) |

Capacity check: `local-nas` has ~3.67 TB free on `bulk-storage` and ~1.65 TB
free on `archive`; the irreplaceable LINDA subset fits after triage.

## 4. Service migration matrix

| Service | Current host | Target | Status / gate |
|---|---|---|---|
| Nextcloud (data) | `remote-worker` + B2 | archive on `local-nas`; B2 copy retained | **Gate 0** — export + verify before disabling |
| Nextcloud (service) | `remote-worker` | retire, or read-only archive UI | O-3 |
| MinIO / backup buckets | `local-nas` | stays | — |
| Gitea + LDAP | `local-nas` + `cortex-alpha` | `local-nas` (if retained) | O-4 |
| Prometheus / Grafana | `local-nas` | stays | — |
| Public web / client sites | `remote-worker` | stays pending advisory | D-13.7 |
| ACME | `remote-worker` (+ cortex) | `remote-worker` | — |
| DNS / DHCP / WG hub | `cortex-alpha` | `local-nas` or ISP router | O-1 |
| Cache + CI runners | `remote-builder` | late termination ≥ 1 month | D-13.3 |
| AI stack | `LINDA`, `alpha-three`, `pillar-of-autum` | retire/defer; `hyperhyper` viable | D-13.8 |
| Windows VM estate | `LINDA` | archive only | Gate 0 |
| Game server backups | `gaming-host-1` → MinIO/B2 | verify B2 copy; pull final local copy | Gate 0 |
| Print controller | `print-controller` | status open | O-5 |

## 5. Seed manifest

| Artifact | Requirement | Verification |
|---|---|---|
| Source | `git bundle --all` + `flake.lock` + `goldens/`; tag `last-known-good-2026-11-28` | clone bundle in `/tmp`; `git fsck` |
| Keys | secrix ciphertext + John88 master key + host/WG keys, two offline copies | decrypt a sample secrix file on an authorised host |
| Data | one verified copy on `local-nas`; one offsite (B2, paid up) or cold disk | `rclone check`; checksum manifest |
| Boot media | `x86-bootstrap`, `arm-bootstrap`, NixOS ISO, optional `nix copy --to file://` closure | boot in a VM / spare disk |
| Rebuild proof | restore drill: bundle → secrets → `nixos-install` → topology edit → ACME | completed once before transit |

## 6. Decommission order

1. **Gate 0 — preserve.** Tag/bundle repo; verify key custody; export Nextcloud
   bucket and MinIO/B2 archives to `local-nas`; pull gaming-host-1 final
   backups; stop uploads only after verification.
2. **Gate 1 — replace the hub.** Stand up DNS/DHCP/WG on `local-nas` (or ISP
   router), test from outside, then retire `cortex-alpha`.
3. **Gate 2 — retire workstations.** Move LINDA data, archive the VM estate,
   adapt `terminal-zero` (or upgrade `display-1`), then shut down `LINDA` and
   `terminal-nx-01`.
4. **Gate 3 — late terminations.** `remote-builder` at the end of the
   one-month window; `gaming-host-1` once its backups are verified.
5. **Gate 4 — clean.** Remove stale DDNS records; revoke keys/tokens; wipe
   disks before disposal; record the final seed manifest.

## 7. Open decisions

| ID | Decision | Blocks |
|---|---|---|
| O-1 | Gateway replacement: ISP router vs `local-nas` vs new device (NIC/VLAN design) | `cortex-alpha` shutdown |
| O-2 | Fallback computing: re-task `terminal-zero` vs upgrade `display-1` | `terminal-zero` / `LINDA` shutdown |
| O-3 | Nextcloud: retire entirely or expose a read-only archive | Nextcloud service retirement |
| O-4 | Gitea/LDAP: retain on `local-nas` or retire with the forge | LDAP/cortex shutdown |
| O-5 | Disposition of `alpha-three`, `pillar-of-autum`, `print-controller`, Pi estate | physical fold-down |
| O-6 | Client-site contractual advisory | `remote-worker` scope |
| O-7 | Data retention / destruction schedule | Gate 4 |
| O-8 | Keep `remote-builder` beyond one month or go fully dark | late termination |

## 8. Guardrails

- Frozen revision is the rebuild blueprint: **do not delete** machines,
  topology, or goldens from it.
- B2 is paid up and is the offsite copy; **do not cancel** in this phase.
- No golden regeneration for decommissioning; changes that alter evaluation
  are intentional and get user-authorised goldens on the decommission branch.
- No `nix flake update`; no deploys from the frozen branch.
- Revoke credentials after every host retirement; wipe disks before disposal.
