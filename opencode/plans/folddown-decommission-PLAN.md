# Fold-Down Decommission — Execution Plan

**Branch:** `folddown/decommission` (from merged `main`)
**Frozen reference:** `jb/phase-C` @ `a555af0` — tag `last-known-good-2026-11-28`
**Doctrine:** [`documentation/folddown-and-transit.md`](../../documentation/folddown-and-transit.md)
**Status:** ACTIVE — Gate 0 in progress (0.9–0.10 backup/telemetry verification
pending). Gate 1 blocked on O-1/O-9/O-12; Gate 2 (local-nas black box) blocked
on Gate 0.9–0.10, Gate 1, O-4, and O-13; Gate 4 on O-10. `LINDA` is retained as
primary compute and last-stand virtualiser; `cortex-alpha` is retained as LAN
gateway.
**Progress (2026-11-28):** 0.1–0.3 complete — tag pushed; bundle created at
`/speed-storage/bargman-tech/folddown-2026-11-28/` and clone/`fsck` verified;
`flake.lock` + `goldens/` copied with SHA256SUMS. Second physical offline copy
outstanding.

> **Prime rule:** preserve before mutate. No host is powered down, no service
> retired, and no storage is wiped until the data it holds is copied and
> verified somewhere else.

---

## Gate 0 — Preserve (no user decision required)

| # | Task | Acceptance |
|---|---|---|
| 0.1 | Tag the frozen revision `last-known-good-2026-11-28` | tag resolves to `a555af0` |
| 0.2 | `git bundle create … --all`; store two offline copies | clone the bundle in `/tmp`; `git fsck` clean |
| 0.3 | Copy `flake.lock`, `goldens/`, `secrets/` to the same media | byte-identical checksums |
| 0.4 | Verify key custody: decrypt one sample secrix file on an authorised host | plaintext matches expected; no key copied to new media unencrypted |
| 0.5 | `rclone lsf` / `rclone size` both B2 buckets; record counts and bytes | inventory committed to this plan (no secrets) |
| 0.6 | Export `b2:nextcloud-darthpjb` → `local-nas` archive path | `rclone check` clean; object count matches |
| 0.7 | Export `b2:minio-backup-bargman` → `local-nas` archive path | `rclone check` clean; known 743 GB history accounted for |
| 0.8 | Pull `gaming-host-1:/bulk-storage/backups` final copy | local copy verified; B2 copy already present |
| 0.9 | Verify backup integrity: `rclone check`, checksum manifests, object counts | no mismatch; verification recorded |
| 0.10 | Inventory `local-nas` telemetry (Prometheus TSDB, Grafana DB, sizes) | inventory committed without secrets |
| 0.11 | Stop upload timers only after 0.6–0.10 pass | no further B2 writes except deliberate archive refresh |

**Measured 2026-11-28 (`deploy@local-nas -p 1108`):** Prometheus TSDB is at
`/var/lib/prometheus2/data` — **2.4 GiB / 2,566,778,509 bytes**, 23 blocks,
WAL 209 MiB, `chunks_head` 20 MiB; earliest block 2026-11-12T18:00Z, latest
2026-11-28T02:08Z. Grafana state `/var/lib/grafana` is 103 MiB. Both live on
`/dev/sdd1` (ext4, 212 GB total, 39 GB used, 162 GB free) — **not** on the ZFS
pools and **not** in B2/MinIO backups.

**Destination convention:** `/bulk-storage/NAS-ARCHIVE/ARCHIVE/nextcloud` and
`…/b2-minio-backup` (bind-mounted archive pool). Confirm free space first:
`zfs list -o name,used,avail bulk-storage archive`.

## Gate 1 — Minimal set (blocked: O-1, O-9)

1. `cortex-alpha`: keep LAN router/NAT, DHCP/DNS, WireGuard hub; add and test a
   mobile-data WAN fallback (USB tether/4G-5G) and low-TTL local DNS cache.
2. `pillar-of-autum`: enable the local web gateway, TLS/ACME, LiteLLM **control
   plane**, and Open-WebUI; do **not** enable local inference.
3. `display-1`: minimal display/console path.
4. `terminal-zero`: operator fallback computing; local console without WAN.
5. **Move Prometheus/Grafana to pillar**: Prometheus `:9090` (LiteLLM owns
   `:8080`), Grafana `:3101`; cap retention; update vhosts/DNS; verify with
   local-nas off.
6. Validate with `LINDA` and `local-nas` powered off: DHCP/DNS, WG, web UI,
   console, monitoring, deferred cert renewal.
7. Set the low-power/data budgets (O-9) and record them.

**Acceptance:** the four-system minimum operates a full internal scenario,
including monitoring without local-nas.

## Gate 2 — local-nas black box (blocked: Gate 0, Gate 1, O-4)

1. Confirm backup integrity (Gate 0.9) and telemetry inventory (0.10).
2. Resolve O-4: migrate Gitea/LDAP off local-nas or retire with the forge.
3. Power down `local-nas`; retain every disk/array intact as the data and
   telemetry black box.
4. Label the chassis and disks; record what is on them; do not wipe, re-import,
   or repurpose without a user ruling.
5. Keep the old Prometheus TSDB on the black box unless O-13 rules a copy to
   pillar.

**Acceptance:** local-nas is off; monitoring continues on pillar; the black box
is intact and documented.

## Gate 3 — Compute consolidation (blocked: Gate 1)

1. Move inference and heavy processing to `LINDA`; define which backends start
   on demand and which stay resident.
2. Move LiteLLM/Open-WebUI from `alpha-three` to `pillar-of-autum`; keep
   `127.0.0.1` co-location; cut DNS/vhosts over with rollback to alpha-three.
3. Retain LINDA’s `var-lib-libvirt` as the last-stand VM estate; verify the B2
   copy.
4. Release `alpha-three` after cutover; drop its NVIDIA exporter/tooling.
5. Preserve `terminal-nx-01` data; release it.

**Acceptance:** inference works from LINDA; gateway works from pillar; alpha-three
can be powered off without service loss; VM estate restores from two copies.

## Gate 4 — Pair (blocked: O-10)

1. Establish `pillar-of-autum` // `remote-worker` ingress and TLS.
2. Decide whether pillar or remote-worker subsumes the other, and the timing.
3. Test from both sides: WG-only access, public/client vhosts, ACME renewal.
4. Keep `local-nas` optional: data duplicated to LINDA/offline before any
   worst-case power-down.

**Acceptance:** the pair survives a full external test with `local-nas` off.

## Gate 5 — Late terminations and releases (≥ 1 month, D-13.3)

1. `remote-builder`: cache/runners stay until the window closes; then
   unregister runners, remove DNS, terminate.
2. `gaming-host-1`: terminate after Gate 0.8–0.9 verification and DNS removal.
3. `alpha-one`: mothball/release; keep config + golden; child repo optional
   later.
4. `remote-worker`: **only** after the client advisory (O-6) and Nextcloud
   retirement (O-3); it is the offsite seed, not a cost cut.

## Gate 6 — Clean

1. Remove stale DDNS records; keep only the retained endpoints.
2. Revoke runner, API, and provider tokens tied to retired hosts.
3. Wipe every disk leaving the premises (ZFS labels, VM images, SSH keys).
4. Record the final seed manifest, storage locations, and key custody.

---

## Change control

- One commit per gate; no golden regeneration unless evaluation actually changes.
- Any evaluation change is intentional and carries user-authorised goldens.
- The frozen tag is never rewritten; `main` carries the merged documentation.
- No `nix flake update`, no deploys from the frozen revision.
