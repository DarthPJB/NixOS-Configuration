# Fold-Down Decommission — Execution Plan

**Branch:** `folddown/decommission` (from merged `main`)
**Frozen reference:** `jb/phase-C` @ `a555af0` — tag `last-known-good-2026-11-28`
**Doctrine:** [`documentation/folddown-and-transit.md`](../../documentation/folddown-and-transit.md)
**Status:** ACTIVE — Gate 0 in progress (0.9–0.10 backup/telemetry verification
pending). Gate 1 blocked on O-1/O-9/O-12; Gate 2 (LiteLLM + database
consolidation) blocked on Gate 1 and O-14; Gate 3 (local-nas black box) blocked
on Gate 0.9–0.10, Gate 1, Gate 2, O-4, and O-13; Gate 4 on O-10. `LINDA` is
retained as primary compute and last-stand virtualiser; `cortex-alpha` is
retained as LAN gateway.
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
5. **Stand up Prometheus/Grafana on pillar**: Prometheus `:9090` (LiteLLM owns
   `:8080`), Grafana `:3101`; cap retention; update vhosts/DNS.
6. **Copy the telemetry (D-16):** stop local-nas Prometheus, copy
   `/var/lib/prometheus2/data` (2.4 GiB) to pillar's data dir, restore
   ownership, start pillar Prometheus against it, and verify block count/time
   range and a historical query. Copy `/var/lib/grafana` (103 MiB) only if
   Grafana state continuity is wanted.
7. Validate with `LINDA` and `local-nas` powered off: DHCP/DNS, WG, web UI,
   console, monitoring, deferred cert renewal.
8. Set the low-power/data budgets (O-9) and record them.

**Acceptance:** the four-system minimum operates a full internal scenario,
including historical monitoring without local-nas.

## Gate 2 — Compute and database consolidation (blocked: Gate 1)

1. Move inference and heavy processing to `LINDA`; define which backends start
   on demand and which stay resident.
2. Move LiteLLM/Open-WebUI from `alpha-three` to `pillar-of-autum`; keep
   `127.0.0.1` co-location; cut DNS/vhosts over with rollback to alpha-three.
3. **Migrate the PostgreSQL `litellm` database off local-nas** (dump/restore to
   a pillar Postgres, or rule SQLite); update `DATABASE_URL`; verify keys and
   spend logs.
4. Retain LINDA’s `var-lib-libvirt` as the last-stand VM estate; verify the B2
   copy.
5. Release `alpha-three` after cutover; drop its NVIDIA exporter/tooling.
6. Preserve `terminal-nx-01` data; release it.

**Acceptance:** inference works from LINDA; gateway and LiteLLM DB work from
pillar; alpha-three can be powered off without service loss; VM estate restores
from two copies.

## Gate 3 — local-nas black box (blocked: Gate 0, Gate 1, Gate 2, O-4)

1. Confirm backup integrity (Gate 0.9) and telemetry inventory (0.10).
2. Resolve O-4: migrate Gitea/LDAP off local-nas or retire with the forge.
3. Power down `local-nas`; retain every disk/array intact as the data and
   telemetry black box.
4. Label the chassis and disks; record what is on them; do not wipe, re-import,
   or repurpose without a user ruling.
5. Keep the source TSDB copy on the black box; the pillar copy is the live one.

**Acceptance:** local-nas is off; monitoring and LiteLLM continue on pillar; the
black box is intact and documented.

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

## Transfer requirements — Prometheus + LiteLLM

### Prometheus / Grafana → pillar

- **Code:** parameterise Grafana’s hardcoded `http_addr`; move Prometheus to
  `:9090` (LiteLLM owns `:8080`); set a retention/size cap; restrict firewall
  to `wireg0`; prune local-nas/decommissioned targets; add pillar self-scrape.
- **Pillar:** import `services/prometheus.nix` with `listen-addr =
  "10.88.127.110"`; verify disk (165 GB free) and RAM (14 GB) headroom.
- **Data:** stop local-nas Prometheus; copy `/var/lib/prometheus2/data`
  (2.4 GiB, 23 blocks); restore `prometheus:prometheus` ownership; start
  pillar Prometheus against it; verify a historical query. Copy
  `/var/lib/grafana` (103 MiB) only if state continuity is wanted.
- **Ingress:** update cortex vhosts `prometheus`/`grafana` to proxy to
  `10.88.127.110:9090` / `:3101`; DNS names stay on cortex.
- **Goldens:** `local-nas`, `pillar-of-autum`, `cortex-alpha`.

### LiteLLM / Open-WebUI → pillar

- **Code:** import `services/litellm.nix` + `services/ollama-ui.nix` on pillar;
  copy the backend block; point pillar’s local backend at `127.0.0.1:11434`;
  remove or mark optional any pillar backends if inference is LINDA-only.
- **Secrets:** `litellm-env`, `litellm-master`, `open-webui-env`.
- **Database:** PostgreSQL `litellm` lives on local-nas
  (`/bulk-storage/postgres`). Dump/restore to a pillar Postgres (or rule
  SQLite), update `DATABASE_URL`, and verify keys/spend logs **before** the
  black box is sealed.
- **Ports:** LiteLLM `:8080`, Open-WebUI `:8081`, Prometheus `:9090`, Grafana
  `:3101`, nginx `:443`.
- **Ingress:** move `agentic-gateway`/`ollama` vhosts to cortex (existing
  wildcard; proxy to pillar) or to pillar with its own ACME; update DNS
  `agentic-gateway`/`ollama`; preserve 1200 s proxy timeouts.
- **Monitoring:** update LiteLLM `/metrics` scrape from `10.88.127.107:8080`
  to pillar.
- **State:** copy `/var/lib/open-webui` if chat/user state matters.
- **Cutover:** keep alpha-three running; test `/v1/models`, `/health`, a LINDA
  completion, and the UI; then release alpha-three.
- **Goldens:** `alpha-three`, `pillar-of-autum`, `cortex-alpha`.

### Gate dependency

Gate 1: Prometheus/Grafana + TSDB copy. Gate 2: LiteLLM/UI + DB migration +
alpha-three release. Gate 3: local-nas black box.

---

## Change control

- One commit per gate; no golden regeneration unless evaluation actually changes.
- Any evaluation change is intentional and carries user-authorised goldens.
- The frozen tag is never rewritten; `main` carries the merged documentation.
- No `nix flake update`, no deploys from the frozen revision.
