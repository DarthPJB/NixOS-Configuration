# Fold-Down Decommission — Execution Plan

**Branch:** `folddown/decommission` (from merged `main`)
**Frozen reference:** `jb/phase-C` @ `a555af0` — tag `last-known-good-2026-11-28`
**Doctrine:** [`documentation/folddown-and-transit.md`](../../documentation/folddown-and-transit.md)
**Status:** ACTIVE — Gate 0 in progress (0.9–0.10 backup/telemetry verification
pending). Gate 1 blocked on O-1/O-9; Gate 2 (services/database) blocked on Gate
1; Gate 3 (local-nas black box) blocked on Gate 0.9–0.10, Gate 1, Gate 2.
O-4/O-10/O-12/O-14 are resolved by D-17; golden registration is deferred
post-completion (N-2). `LINDA` is retained as primary compute and last-stand
virtualiser; `cortex-alpha` is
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
5. **Stand up Prometheus/Grafana on pillar**: Prometheus `:8080` (same as the
   prior NAS service; **LiteLLM moves to `:4000`**), Grafana `:3101`; cap
   retention; reduced scrape set; update vhosts/DNS.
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

## Gate 2 — Services and database consolidation (blocked: Gate 1)

1. Move inference and heavy processing to `LINDA`; define which backends start
   on demand and which stay resident.
2. Move LiteLLM/Open-WebUI from `alpha-three` to `pillar-of-autum`
   (`:4000`/`:8081`); keep `127.0.0.1` co-location; cut DNS/vhosts over with
   rollback to alpha-three.
3. **Migrate the PostgreSQL `litellm` database to a new Postgres on pillar**
   (dump/restore); update `DATABASE_URL`; verify keys and spend logs.
4. **Keep LDAP on `cortex-alpha`; retire Nextcloud.** Gitea migration is
   **not required** for the black box — local-nas Gitea data is expendable
   (D-19). If the forge service is retained, rebuild/migrate it separately.
5. Retain LINDA’s `var-lib-libvirt` as the last-stand VM estate; verify the B2
   copy.
6. Release `alpha-three` after cutover; drop its NVIDIA exporter/tooling.
7. Retain `terminal-nx-01` as high priority; retain `remote-builder` medium.

**Acceptance:** inference works from LINDA; LiteLLM `:4000` works from pillar;
alpha-three can be powered off without service loss; VM estate restores from
two copies; forge disposition is explicitly accepted under D-19.

## Gate 3 — local-nas black box — complete

1. Non-expendable backup integrity (Gate 0.9) and telemetry inventory (0.10)
   verified.
2. LDAP remains on cortex; local-nas Gitea/Nextcloud data is expendable and may
   be lost (D-19).
3. `local-nas` was powered down on 2026-11-29; moved to `dormantConfigurations`
   (D-20); retain **every** disk/array intact as the full-retention system
   archive.
4. Label the chassis and disks; record what is on them; **never wipe, re-import,
   or repurpose**.
5. Keep the source TSDB copy on the black box; the pillar copy is the live one.

**Acceptance:** local-nas is off and dormant; monitoring and LiteLLM continue on
pillar; the black box is intact and documented; loss of local-nas
Gitea/Nextcloud data is accepted under D-19.

## Gate 4 — Pair (blocked: O-10)

1. Maintain `remote-worker` as primary; establish its TLS/ACME vhosts.
2. If remote-worker fails, allow `pillar-of-autum` to subsume it as the general
   local nginx gateway.
3. Test from both sides: WG-only access, public/client vhosts, ACME renewal.
4. Keep `local-nas` intact as the archive; do not use it as a runtime host.

**Acceptance:** the pair survives a full external test with `local-nas` off.

## Gate 5 — Releases

1. `gaming-host-1`: terminate after Gate 0.8–0.9 verification and DNS removal.
2. `alpha-one`: mothball in-tree; keep config + golden; no child repo.
3. `remote-builder`: **retained medium priority** — do not terminate.
4. `terminal-nx-01`: **retained high priority** — do not release.
5. `remote-worker`: maintained as primary; client scope untouched (O-6).

## Gate 6 — Clean

1. Remove stale DDNS records; keep only the retained endpoints.
2. Revoke runner, API, and provider tokens tied to retired hosts.
3. Wipe every disk leaving the premises **except `local-nas`**, which is the
   full-retention system archive.
4. Verify the WireGuard peer set (19) and record the final seed manifest,
   storage locations, and key custody.

---

## Transfer requirements — Prometheus + LiteLLM

### Prometheus / Grafana → pillar

- **Code:** parameterise Grafana’s hardcoded `http_addr`; move Prometheus to
  `:8080` (LiteLLM moves to `:4000`); set a retention/size cap; restrict firewall
  to `wireg0`; prune local-nas/decommissioned targets; add pillar self-scrape.
- **Pillar:** import `services/prometheus.nix` with `listen-addr =
  "10.88.127.110"`; verify disk (165 GB free) and RAM (14 GB) headroom.
- **Data:** stop local-nas Prometheus; copy `/var/lib/prometheus2/data`
  (2.4 GiB, 23 blocks); restore `prometheus:prometheus` ownership; start
  pillar Prometheus against it; verify a historical query. Copy
  `/var/lib/grafana` (103 MiB) only if state continuity is wanted.
- **Ingress:** update cortex vhosts `prometheus`/`grafana` to proxy to
  `10.88.127.110:8080` / `:3101`; DNS names stay on cortex. Pillar also gets
  secrix DNS-01 ACME per fleet protocol (D-17).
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
- **Ports:** LiteLLM **`:4000`**, Open-WebUI `:8081`, Prometheus `:8080`,
  Grafana `:3101`, nginx `:443` — LiteLLM moves because Prometheus keeps the
  prior NAS port.
- **Ingress:** move `agentic-gateway`/`ollama` vhosts to pillar (or cortex) with
  **secrix DNS-01 ACME**; update DNS `agentic-gateway`/`ollama`; preserve
  1200 s proxy timeouts.
- **Monitoring:** update LiteLLM `/metrics` scrape from `10.88.127.107:8080`
  to pillar `:4000`.
- **State:** copy `/var/lib/open-webui` if chat/user state matters.
- **Cutover:** keep alpha-three running; test `/v1/models`, `/health`, a LINDA
  completion, and the UI; then release alpha-three.
- **Goldens:** `alpha-three`, `pillar-of-autum`, `cortex-alpha`.

### Gitea / LDAP disposition (D-19)

- **Gitea:** local-nas Gitea data is **expendable**; migration is **not
  required** for local-nas power-down. If the forge service is retained, rebuild
  or migrate it separately; remote-worker capacity is then a separate decision.
- **LDAP:** stays on `cortex-alpha`.
- **Nextcloud:** retire; local-nas Nextcloud data is expendable (D-19).
- **Goldens:** `local-nas`, `remote-worker`, `cortex-alpha` only if the optional
  forge migration is actually performed.

### WireGuard restoration checks (D-18)

- Keep all WG public/private keys and topology peer entries.
- `ssh -p 1108 deploy@cortex-alpha 'sudo wg show wireg0 peers | wc -l'`
  should remain **19** unless a peer is deliberately added.
- Test a retained peer handshake after each release; never prune the hub.

### Gate dependency

Gate 1: Prometheus/Grafana + TSDB copy. Gate 2: LiteLLM/UI + alpha-three
release; Gitea migration is optional and not a black-box blocker (D-19). Gate 3:
local-nas black box.

---

## Code change sequence — next commits

Do these in order. **N-2 applies:** intermediate commits may diverge from the
goldens; do **not** regenerate goldens or deploy until the transfer is complete.

1. **Refactor-only (no behaviour change).**
   - `services/prometheus.nix`: parameterise Grafana `http_addr`; keep
     Prometheus `:8080`; add `retentionTime`/size cap; restrict firewall to
     `wireg0`; make scrape targets filterable; add pillar self-scrape.
   - `services/litellm.nix`: remove hardcoded `port = 8080`; use the existing
     option (default stays 8080).
   - `services/ollama-ui.nix`: derive `OPENAI_API_BASE_URL` from
     `config.services.litellm.port`.
   - Do not change machine imports yet.
   - Validate: eval/build `pillar-of-autum` and `alpha-three`; goldens unchanged.
2. **Pillar service surface.**
   - `machines/pillar-of-autum/default.nix`: import `prometheus.nix` with
     `listen-addr = "10.88.127.110"`, `litellm.nix` (`port = 4000`),
     `ollama-ui.nix`, `acme_server.nix` (Porkbun DNS-01), and metrics.
   - Copy LiteLLM backends; pillar backend → `127.0.0.1:11434`; remove/mark
     optional pillar backends if inference is LINDA-only.
   - Add secrets: `open-webui-env`, `litellm-master`, `grafana_secret_key`.
   - Add a pillar PostgreSQL (`litellm` DB/user); parameterise
     `server_services/postgres.nix` `dataDir` instead of hardcoding
     `/bulk-storage/postgres`.
   - Validate: eval/build pillar; no deploy.
3. **Topology and ingress.**
   - `topology/pillar-of-autum.json`: vhosts `prometheus`/`grafana`/
     `agentic-gateway`/`ollama`; WG ports `443`, `8080`, `3101`, `4000`,
     `8081`; ACME host.
   - `topology/cortex-alpha.json`: point DNS to pillar (`10.88.127.110`);
     remove the old proxy vhosts after cutover.
   - `topology/alpha-three.json`: remove its vhosts after cutover.
   - Validate eval; check no port collisions (`8080` Prometheus, `4000`
     LiteLLM, `8081` Open-WebUI, `3101` Grafana).
4. **(Optional) Gitea move — only if the forge is retained.**
   - Local-nas Gitea data is expendable and migration is **not required** for
     the black box (D-19).
   - If retained: parameterise `server_services/gitea.nix` / `git-ssh.nix`
     paths and DB location; import on `remote-worker`; keep LDAP on
     `cortex-alpha`; update vhosts/DNS and verify disk headroom.
5. **Remove old imports.**
   - Remove `prometheus.nix` from `machines/local-nas`.
   - Remove `litellm.nix`, `ollama-ui.nix`, `zeroclaw.nix`, and alpha-three
     vhosts after cutover.
   - Keep `local-nas` registered as the archive/black box; do not delete its
     machine config or topology.
6. **Post-completion (N-2).**
   - Regenerate goldens for `local-nas`, `pillar-of-autum`, `cortex-alpha`,
     `alpha-three`, and `remote-worker`.
   - `nix run .#validate-goldens --option builders '' -- <machine>` each.
   - Build toplevels; deploy only on user authority.

**Per-commit validation:** `nix build
.#nixosConfigurations.<host>.config.system.build.toplevel --dry-run --option
builders ''`; `nix flake check`; no golden validation until step 6; no deploy.

---

## Change control

- One commit per gate; no golden regeneration until step 6 (N-2).
- Intermediate evaluation changes are intentional; goldens are registered
  post-completion under user authority.
- The frozen tag is never rewritten; `main` carries the merged documentation.
- No `nix flake update`, no deploys from the frozen revision.
