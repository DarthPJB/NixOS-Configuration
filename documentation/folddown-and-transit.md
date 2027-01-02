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
| D-13.3 | ~~**Remote cache and runners are late termination** — at least a one-month horizon from 2026-11-28.~~ **Superseded by D-17:** `remote-builder` is retained as a medium-priority service; cost is acceptable. |
| D-13.4 | **Seed pair:** `local-nas` (onsite) and `remote-worker` (offsite), or equivalent deployment criteria. **Amended by D-13.12/D-14/D-15:** the local web gateway is `pillar-of-autum` paired with `remote-worker`; `local-nas` remains storage/forge (monitoring moves to pillar) and becomes the data/telemetry black box. |
| D-13.5 | **Final local shutdown (initial ruling, amended by D-13.10–D-13.13):** `LINDA`, `terminal-nx-01`, `terminal-zero`, `cortex-alpha`. `alpha-one` is already offline. **`LINDA`, `terminal-zero`, and `cortex-alpha` are retained as the minimal set; `terminal-nx-01` is retained as a high-priority system (D-17).** |
| D-13.6 | **Fallback computing:** `terminal-zero` is adapted to fallback computing, **or** `display-1` is upgraded. **Amended: both are retained in the minimal set — `terminal-zero` as the operator fallback, `display-1` as the minimal display/console.** |
| D-13.7 | **Client sites:** contractual status awaited; no termination until advisory is complete. |
| D-13.8 | **`hyperhyper` remains viable for the near future.** |
| D-13.9 | **Documentation first; then merge `jb/phase-C`; then decommission on a new branch.** |
| D-13.10 | **Worst-case minimal set:** `pillar-of-autum` + `display-1` + `cortex-alpha` + `terminal-zero`. These four must be prepared to run the minimal scenario. |
| D-13.11 | **Heavy processing moves to `LINDA`:** all inference and other heavy compute; LINDA is the primary compute host and **last-stand primary virtualiser**, and is retained. |
| D-13.12 | **`pillar-of-autum` subsumes all non-inference roles** and becomes the **primary local web gateway**, paired with `remote-worker`; later one may subsume the other (§7 O-10). |
| D-13.13 | **`cortex-alpha` remains the local LAN gateway router**; a **mobile-data WAN** fallback may be required in the worst case. |
| D-13.14 | **Low-power / low-bandwidth operation** is a design requirement for the local systems, not an afterthought. |
| D-15 | **Monitoring reroute and local-nas black box (2026-11-28).** Prometheus/Grafana move off `local-nas` to **`pillar-of-autum`** (recommended; `remote-builder` was the fallback option, but D-17 retains it as medium priority). After backup integrity is verified, `local-nas` is **mothballed as a black box of data and telemetry** — powered down, disks/arrays retained, not wiped or repurposed. Measured 2026-11-28: `/var/lib/prometheus2/data` is **2.4 GiB** (23 blocks; WAL 209 MiB) on local-nas root ext4, plus 103 MiB Grafana state. |
| D-16 | **Telemetry copy to pillar (2026-11-28).** Once the pillar Prometheus instance is stood up, **stop the local-nas Prometheus, copy `/var/lib/prometheus2/data` (2.4 GiB, 23 blocks) to pillar, restore ownership, and start pillar Prometheus against the copied data**; verify block count and historical queries. Copy the 103 MiB Grafana state if continuity is wanted (dashboards themselves regenerate from Nix). The source remains on `local-nas` until the copy is verified. **Superseded by user decision: LiteLLM DB/Prisma was disabled; no database migration was performed.** |
| D-17 | **Transfer and retention rulings (2026-11-28).** (1) **LiteLLM database:** new PostgreSQL on `pillar-of-autum`. (2) **Gitea → `remote-worker`; LDAP stays on `cortex-alpha`.** (3) **Prometheus keeps the prior NAS port `:8080`**, with a **reduced scrape set**; **LiteLLM moves to `:4000`** to avoid the collision (Open-WebUI stays `:8081`). (4) **All systems terminate TLS with secrix-backed DNS-01 ACME** per fleet protocol. (5) **Golden registration/regeneration is post-completion** (N-2); do not regenerate early. (6) **Remote-worker scope is untouched** pending client advisory (O-6). (7) **Nextcloud is retired** (data archived). (8) **`terminal-nx-01` is retained as high priority**; **`print-controller` stays active in low-power standby**. (9) **`remote-builder` is retained as medium priority** (supersedes D-13.3). (10) **Remote-worker is maintained as primary; fallback is subsumption into pillar as the general local nginx gateway** (O-10). (11) **`zeroclaw` is retired in favour of OpenCode Web UI** (O-11). (12) **`local-nas` has FULL DATA RETENTION — system archival data**; never wipe or repurpose (O-7). (13) **`alpha-one` is mothballed in-tree** (O-18). (14) **Core systems confirmed** (O-20). **Amended by D-19:** local-nas Gitea/Nextcloud data is expendable; Gitea migration is not a black-box blocker. **LiteLLM DB/Prisma was subsequently disabled; no DB migration.** |
| D-18 | **WireGuard restoration invariant (2026-11-28).** All WireGuard keys and peer authorisations are **retained and valid** for routing/restoration. `cortex-alpha` remains the hub. As long as cortex DNS and outbound networking are active, the hub will admit known peers so mothballed or released systems can be restored. **Do not prune peer entries, rotate keys, or delete `secrets/public_keys/wireguard/*` / `secrets/private_keys/wireguard/*` during the fold-down.** |
| D-19 | **Local-nas Gitea/Nextcloud data is expendable; power-down intended (user, 2026-11-29).** Gitea and Nextcloud data held on `local-nas` may be lost and **require no migration, export, or verification** before the black box is sealed. Gitea migration to `remote-worker` is **not a blocker** for local-nas power-down; if the forge service is retained, it must be rebuilt/migrated separately. All other non-expendable local-nas archival data remains covered by D-17(12). The user intends to **power down `local-nas` in the near future**, after the non-expendable data and monitoring cutover are verified. |
| D-20 | **Local-nas powered down and dormant (user, 2026-11-29).** `local-nas` is powered down and moved to `dormantConfigurations`. Machine config, topology, golden, and WireGuard peer/key remain in-tree (D-18); re-activation requires explicit power-on and deployment. Local-nas is no longer an active scrape target. |
| D-21 | **Display-1 is display/console-only; final image (user, 2026-11-30).** `display-1` is retained solely as the minimal display/console. It is **not** an aarch64 builder; package additions are made with `nix-shell`/`nix-env` through public caches until `arm-builder` is restored. The display stack is two vertically tiled windows: LibreWolf on Grafana `fleet-cpu-disk-light`, and VLC playing the prefetched `/nix/store/6vwr7r6ia9l504j51psgapji79k3q0k3-video-mix` directory. The current display configuration is frozen as the **last working image** for display-1. Build and archive that image during `arm-builder`’s final build wave, then release `arm-builder` from active duty; retain its config, image/closure, and keys as a **cold-restorable** aarch64 builder. No further display-1 image rebuilds are expected. |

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
                     Prometheus :8080 / Grafana :3101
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
| Local web gateway / TLS / ACME | `pillar-of-autum` | **secrix DNS-01 ACME on every system** |
| LiteLLM control plane (`:4000`) | `pillar-of-autum` | **not inference** — backends on LINDA |
| Open-WebUI (`:8081`) | `pillar-of-autum` | local UI |
| Agent surface | **OpenCode Web UI** | `zeroclaw` retired |
| Inference / heavy compute | `LINDA` | on demand; primary compute |
| Last-stand virtualisation | `LINDA` | libvirt / Windows VM estate |
| Storage / archive | `LINDA` (last stand) / B2 / `local-nas` black box | full retention; local-nas disks retained, powered down |
| Monitoring (Prometheus/Grafana) | **`pillar-of-autum`** | Prometheus **`:8080`**, Grafana `:3101`; reduced scrape set |
| Data/telemetry black box | `local-nas` | **powered down and dormant**; full retention of non-expendable data; never wipe |
| Operator fallback / console | `terminal-zero` | low power |
| High-priority workstation | `terminal-nx-01` | retained; on demand |
| Minimal display / kiosk | `display-1` | low power; display-console only; frozen final image |
| Printing | `print-controller` | low-power standby; active |
| CI / cache | `remote-builder` | medium priority; retained |
| Forge / directory | Gitea on `remote-worker`; LDAP on `cortex-alpha` | forge may be retired if unused |
| Public web / client sites | `remote-worker` | pair; scope untouched (O-6) |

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

### 3.5 Remaining active systems by location

“Active” means still in `nixosConfigurations`. Live status is as observed on
2026-11-29; “offline” systems retain active configuration and can be powered on.

**Onsite**

| System | Live | Role |
|---|---|---|
| `cortex-alpha` | online | LAN router/NAT, DHCP/DNS, WireGuard hub, LDAP |
| `pillar-of-autum` | online | Local gateway, LiteLLM `:4000`, Prometheus/Grafana |
| `LINDA` | online, on demand | Inference/heavy compute, last-stand virtualiser |
| `display-1` | online | Minimal display/console; frozen final image; no builder role |
| `terminal-nx-01` | online | High-priority workstation |
| `display-2` | offline | Display; active configuration |
| `terminal-zero` | online, degraded | Operator fallback; current generation; network/WG/DNS/web validated; `rclone-sync-obsidian-v3` stale lock failed |
| `print-controller` | offline | Klipper printer; low-power standby |
| `arm-builder` | offline | aarch64 builder; final display-1 build wave, then release/cold-retain |

**Offsite**

| System | Live | Role |
|---|---|---|
| `remote-worker` | online | Primary offsite web/ACME pair; client sites |
| `remote-builder` | online | CI and binary cache; medium priority |
| `cluster-box` | offline | Malayalam external/unmanaged; no topology/golden coverage |

**Dormant / powered down**

| System | State | Notes |
|---|---|---|
| `local-nas` | powered down | Full-retention black box; Gitea/Nextcloud data expendable (D-19/D-20) |
| `alpha-one` | offline | Mothballed in-tree |
| `alpha-three` | offline | Released; dormant |
| `gaming-host-1` | **retired; powered off** | No longer in `nixosConfigurations`; DNS/backup confirmation pending |
| `alpha-two`, `storage-array`, `display-0` | offline | Preserved for goldens |

Build/test profiles — `beta-one`, `arm-bootstrap`, `x86-bootstrap`, and
`bargman-greeter-vm` — remain active configurations but are not fleet runtime
systems.

### 3.6 Current cutover status (2026-12-31)

- **Gate 3 — complete (verified 2026-12-31):** `local-nas` was powered down on
  2026-11-29 and moved to `dormantConfigurations` (D-20); monitoring and
  Grafana were migrated to `pillar-of-autum` first, the 2.4 GiB Prometheus TSDB
  was copied to pillar, and historical queries were verified. The gate is
  closed and the black box is sealed.
- **Monitoring:** Prometheus TSDB copied to pillar; historical queries verified;
  local-nas Prometheus/Grafana are no longer live.
- **LiteLLM:** active on pillar `:4000`; database and Prisma disabled by user
  decision.
- **Grafana:** LDAP authentication deployed declaratively; local file-provider
  break-glass admin active; LDAP login confirmed.
- **DNS:** internal and public `agentic-gateway`, `ollama`, `prometheus`, and
  `grafana` point to pillar `10.88.127.110`.
- **Alpha-three:** released and dormant.
- **Terminal-zero:** current generation; networking, WireGuard, DNS, and web
  probes pass. Degraded by `rclone-sync-obsidian-v3` stale bisync lock; console
  validation pending.
- **Gaming-host-1:** powered off and retired; DNS/backup confirmation pending.
- **Display-1:** display-console only; current image is stale. Build/archive
  the frozen final image during arm-builder’s final build wave; no builder role.
- **Arm-builder:** offline; retain as cold-restorable aarch64 builder after the
  display-1 final build; do not wipe config/image/keys.
- **Remaining:** clear/restart terminal-zero rclone sync and validate console;
  build/validate display-1 final image; release arm-builder; O-1 mobile WAN;
  O-9 low-power/data budgets; Gate 4 pair test; cleanup of remote-worker
  Nextcloud leftovers; Gate 6 cleanup and second offline copy.

## 4. Service migration matrix

| Service | Current host | Target | Status / gate |
|---|---|---|---|
| Nextcloud (data) | `remote-worker` + B2 | **local-nas copy expendable; loss accepted** | **D-19** — no local-nas export/verification required |
| Nextcloud (service) | `remote-worker` | **retire** | D-17 / D-19 |
| LiteLLM gateway (control plane) | `alpha-three` | **`pillar-of-autum` `:4000`** | **Deployed** — active on pillar |
| Open-WebUI | `alpha-three` | **`pillar-of-autum` `:8081`** | **Active on pillar; discontinuation decision pending** |
| **LiteLLM database** (PostgreSQL `litellm`) | `local-nas` | **`pillar-of-autum`** — new Postgres | **DB/Prisma disabled by user decision; no migration** |
| **Prometheus TSDB history** | `local-nas` | **copy to pillar** after instance is up | **Done — historical queries verified** |
| zeroclaw / agent surface | `alpha-three` | **retire**; use **OpenCode Web UI** | D-17 |
| OpenCode Web UI | `LINDA` / `pillar-of-autum` | keep as the agent UI | D-17 |
| Inference / heavy compute | `LINDA`, `cluster-box`, `pillar-of-autum` | **`LINDA` primary**; pillar local Ollama manual/optional | D-13.11 |
| Windows VM estate | `LINDA` | **retain** for last-stand virtualisation; B2 archive | D-13.11 |
| MinIO / backup buckets | `local-nas` | preserve; **full data retention** with the black box | Gate 0 |
| Gitea | `local-nas` | **local-nas data expendable (D-19)**; rebuild/migrate only if forge retained | **not a black-box blocker** |
| LDAP | `cortex-alpha` | **stays on cortex** | D-17 |
| Grafana authentication | `pillar-of-autum` | **declarative LDAP + local file-provider admin** | **Deployed; LDAP login verified 2026-11-29** |
| **Prometheus / Grafana** | `local-nas` | **`pillar-of-autum`** — Prometheus `:8080`, reduced scrape set | **Done; TSDB copied, local-nas off** |
| **Local-nas data/telemetry** | `local-nas` | **powered down and dormant (D-20)**; black-box disks retained; Gitea/Nextcloud data expendable (D-19) | **Gate 3 complete** |
| Public web / client sites | `remote-worker` | stays untouched pending advisory | D-17 |
| ACME / TLS | all systems | **secrix DNS-01 ACME on each system** | D-17 |
| DNS / DHCP / WG hub | `cortex-alpha` | **stays**; mobile-data WAN fallback | D-18 |
| Cache + CI runners | `remote-builder` | **retained medium priority** | D-17 |
| Game server backups | `gaming-host-1` → MinIO/B2 | verify B2 copy; pull final local copy | Gate 0 |
| Print controller | `print-controller` | **low-power standby; active** | D-17 |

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
   non-expendable Nextcloud/MinIO/B2 archives; verify backup integrity with
   `rclone check` and checksum manifests; pull `gaming-host-1` final backups;
   inventory the local-nas telemetry (Prometheus TSDB, Grafana DB). **Local-nas
   Gitea/Nextcloud data is expendable (D-19) and needs no export.** Stop uploads
   only after verification.
2. **Gate 1 — minimal set and monitoring.** Prepare `cortex-alpha` (LAN router,
   DHCP/DNS/WG, mobile-data WAN fallback), `pillar-of-autum` (web gateway,
   LiteLLM control, Open-WebUI, **Prometheus `:8080` / Grafana `:3101`**,
   reduced scrape set), `display-1` (minimal display/console; **frozen final
   image**, no builder), and `terminal-zero` (operator fallback). Stand up
   pillar Prometheus, then **copy the 2.4 GiB local-nas TSDB to it** (D-16),
   restore ownership, and verify historical queries. Validate with LINDA and
   `local-nas` powered off.
3. **Gate 2 — services and database consolidation.** Move inference and heavy
   processing to `LINDA`; move LiteLLM/Open-WebUI to `pillar-of-autum`
   (`:4000`/`:8081`); **LDAP stays on `cortex-alpha`**; retire Nextcloud; release
   `alpha-three` after cutover; keep LINDA’s VM estate for last-stand
   virtualisation. **Gitea migration is not required for the black box: local-nas
   Gitea/Nextcloud data is expendable (D-19).**
4. **Gate 3 — local-nas black box — complete.** `local-nas` was powered down on
   2026-11-29 and moved to `dormantConfigurations` (D-20). Retain **all**
   disks/arrays as the full-retention system archive; never wipe or repurpose.
   Loss of local-nas Gitea/Nextcloud data is accepted (D-19).
5. **Gate 4 — pair.** Maintain `remote-worker` as primary; if it fails, allow
   `pillar-of-autum` to subsume it as the general local nginx gateway (O-10).
6. **Gate 5 — releases.** `gaming-host-1` powered off and retired; DNS/backup
   confirmation pending. `display-1` frozen as the final display image; after
   that build, release `arm-builder` from active duty and retain it as a
   cold-restorable builder (D-21). `alpha-one` mothballed in-tree;
   `remote-builder` and `terminal-nx-01` retained; printer in low-power standby.
7. **Gate 6 — clean.** Remove stale DDNS records; revoke keys/tokens; wipe
   disks before disposal; record the final seed manifest. **Verify the
   WireGuard peer set before and after every release** (D-18).

## 7. Open decisions

| ID | Decision | Status |
|---|---|---|
| O-1 | **Mobile-data WAN path** for `cortex-alpha`: USB tether vs 4G/5G modem vs phone hotspot; carrier/data budget | **OPEN** — worst-case LAN |
| O-2 | `terminal-zero` operator fallback + `display-1` minimal display | **RESOLVED** — D-14/D-17 |
| O-3 | Nextcloud service | **RESOLVED — retire**; local-nas Nextcloud copy expendable (D-19) |
| O-4 | Gitea/LDAP | **RESOLVED — LDAP stays `cortex-alpha`; Gitea migration not required for black box; local-nas Gitea data expendable (D-19)** |
| O-5 | Disposition of `alpha-three`, `terminal-nx-01`, printer, Pi estate | **RESOLVED in part** — `terminal-nx-01` retained high priority; printer standby-active; alpha-three release after cutover; Pi estate open |
| O-6 | Client-site contractual advisory | **OPEN** — remote-worker scope untouched |
| O-7 | Data retention / destruction | **RESOLVED — full retention except local-nas Gitea/Nextcloud data, which is expendable (D-19); `local-nas` is system archival data and is intended to be powered down near future** |
| O-8 | `remote-builder` | **RESOLVED — retained medium priority** (supersedes D-13.3) |
| O-9 | Low-power / low-bandwidth budgets | **OPEN** — set power/data/model/sync ceilings |
| O-10 | Pillar ↔ remote-worker subsumption | **RESOLVED — remote-worker primary; pillar fallback local nginx gateway** |
| O-11 | `zeroclaw` | **RESOLVED — retire; use OpenCode Web UI** |
| O-12 | Monitoring target/retention/port | **RESOLVED — pillar, Prometheus `:8080`, reduced scrape set** |
| O-13 | TSDB copy / Grafana state | **RESOLVED — D-16; Grafana 103 MiB optional** |
| O-14 | LiteLLM database | **RESOLVED — new PostgreSQL on pillar** |
| N-1 | TLS/ACME placement | **RESOLVED — secrix DNS-01 ACME on every system** |
| N-2 | Golden registration/regeneration | **DEFERRED — post-completion** |
| N-3 | WireGuard restoration invariant | **RESOLVED — D-18; keys/peers retained** |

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
- **Monitoring lives on pillar, not local-nas.** Use Prometheus `:8080`
  (LiteLLM moves to `:4000`), a retention/size cap, and a reduced scrape set;
  keep the old TSDB on the local-nas black box.
- **No large transfers in the minimal window.** Stage updates and archives
  deliberately; compress; respect the data cap (O-9).
- **Power discipline:** CPU governor/power profile, idle disk spin-down, unused
  radios/GPU off, display blanking, no always-on monitors.
- **Local console first:** `display-1` and `terminal-zero` must provide a usable
  console without the LAN or WAN.

### 8.2 WireGuard restoration invariant (D-18)

- `cortex-alpha` is the restoration anchor: bring up its DNS and outbound
  network first, then the WireGuard hub.
- **All peer entries remain authorised** for routing/restoration, including
  mothballed or released systems.
- **Do not delete or rotate** `secrets/public_keys/wireguard/*`,
  `secrets/private_keys/wireguard/*`, or the peer entries in `topology/*.json`.
- The current hub has **19 active peers**; verify with
  `sudo wg show wireg0 peers | wc -l`.
- Never move `cortex-alpha` to dormant or remove its topology file.
- Restoration test: bring up a retained peer, confirm handshake and allowed
  IPs, then leave the peer set intact.
