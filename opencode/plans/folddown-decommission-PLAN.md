# Fold-Down Decommission — Execution Plan

**Branch:** `folddown/decommission` (from merged `main`)
**Frozen reference:** `jb/phase-C` @ `a555af0` — tag `last-known-good-2026-11-28`
**Doctrine:** [`documentation/folddown-and-transit.md`](../../documentation/folddown-and-transit.md)
**Status:** ACTIVE — Gate 0 may proceed; Gates 1–2 blocked on O-1 / O-2.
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
| 0.9 | Stop upload timers only after 0.6–0.8 pass | no further B2 writes except deliberate archive refresh |

**Destination convention:** `/bulk-storage/NAS-ARCHIVE/ARCHIVE/nextcloud` and
`…/b2-minio-backup` (bind-mounted archive pool). Confirm free space first:
`zfs list -o name,used,avail bulk-storage archive`.

## Gate 1 — Replace the hub (blocked: O-1)

1. Rule O-1: ISP router vs `local-nas` gateway.
2. Stand up DNS/DHCP on the chosen target; move `topology/cortex-alpha.json`
   static records and DHCP reservations.
3. Move the WireGuard hub (`wireg0`, UDP 2108) and the WAN forward.
4. Test from outside: WG handshake, DNS resolution, ACME renewal, remote-worker
   reachability.
5. Only then power down `cortex-alpha`; remove its DDNS record.

**Acceptance:** onsite–offsite pair survives a full external test with
`cortex-alpha` off.

## Gate 2 — Retire workstations (blocked: O-2)

1. Rule O-2: re-task `terminal-zero` **or** upgrade `display-1`.
2. Copy LINDA `bulk-storage/88-FS-V3` (1.17 TB), home/documents subset, and
   `var-lib-libvirt` (0.24 TB) to `local-nas`; verify checksums.
3. Confirm the Windows VM estate exists in B2 and on `local-nas`.
4. Build the fallback workstation config; deploy while LINDA still runs.
5. Shut down `LINDA`, then `terminal-nx-01`, then `terminal-zero` (unless
   re-tasked).
6. Move `terminal-zero`'s remaining data to the seed; wipe disks.

**Acceptance:** fallback computing works; LINDA data is readable from
`local-nas`; VM estate is restorable from two copies.

## Gate 3 — Late terminations (≥ 1 month, D-13.3)

1. `remote-builder`: cache/runners stay until the window closes; then
   unregister runners, remove DNS, terminate.
2. `gaming-host-1`: terminate after Gate 0.8 verification and DNS removal.
3. `remote-worker`: **only** after the client advisory (O-6) and Nextcloud
   retirement (O-3); it is the offsite seed, not a cost cut.

## Gate 4 — Clean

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
