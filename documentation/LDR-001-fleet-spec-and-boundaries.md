# LDR-001 — Fleet Spec, Tracks & Architecture Boundaries

**Type:** Living Decision Record (one living document — corrections in place, never forked)
**Version:** 2.0
**Date:** 2026-11-28
**Author:** USS-Voyager (Captain), for user QA review
**Status:** **D-01 … D-20 RESOLVED** (D-01…D-07 2026-10-05; D-08 staging/production
2026-11-04; D-09…D-11 mayo-split/structure 2026-11-11; D-12 secret-sauce
2026-11-12; D-13 economic fold-down 2026-11-28; D-14 minimal scenario
2026-11-28; D-15 monitoring reroute / local-nas black box 2026-11-28;
D-16 telemetry copy to pillar 2026-11-28; **D-17 transfer/retention rulings
2026-11-28; D-18 WireGuard restoration invariant 2026-11-28; D-19 local-nas
Gitea/Nextcloud data expendable; D-20 local-nas powered down and dormant
2026-11-29**). **Fold-down is
ACTIVE:** `jb/phase-C` @ `a555af0` is the frozen last-known-good;
decommissioning proceeds on `folddown/decommission`. **P4 is PAUSED**; P1–P3
remain complete. Open sub-decisions are O-1…O-14 in
`documentation/folddown-and-transit.md`.
Non-blocking design questions remain (Q-01, Q-02; Q-03 answered by D-08, Q-04 by D-12).

Registers: **R\*** = resolved fact · **F\*** = finding/fault · **D-\*** = decision · **R-F\*** = remediation action

---

## 1. Overall Spec (what we are building)

Synthesized from `AGENTS.md`, shared operational notes (`NIX_FLEET_ENGINEERING_PRINCIPLES.md`,
`infrastructure-2-evaluation-model.md`, `common-infra-strategies.md`,
`strategic_planning_prompt.md`, `promptdeploy-analysis-2026-06-26.md`) and active
documentation. **R-01 … R-09** are statements the documentation must reflect.

| ID | Spec statement | Source |
|---|---|---|
| R-01 | Professional "netrunner infrastructure", not a hobby project. Bargman-Tech production is **siloed in closed infrastructure**; GitHub is for public-facing projects only. | AGENTS.md Build Philosophy |
| R-02 | **Correctness over speed.** A four-hour evaluation is acceptable if it guarantees correctness. Golden tests are ground truth; deployments block on golden mismatch. | AGENTS.md |
| R-03 | **Closed-system builds**: self-hosted runners only. In-house binary cache (`cache.johnbargman.net`) is operational. Approved third parties: FlakeHub (inputs), `install.determinate.systems`, `cache.nixos.org`. No other intermediary without explicit user authority. | AGENTS.md (updated 2026-10-05) |
| R-04 | **Flake-only doctrine** on Determinate Nix: no home-manager, no flake-parts, no flake-utils; never edit `/nix/store`; **Flake Schemas on every flake output** (stated mandatory in shared principles — see F-22 gap). | NIX_FLEET_ENGINEERING_PRINCIPLES.md |
| R-05 | **Two-layer topology architecture**: `topology/<machine>.json` → pure `gen*` generators (via `mktopology`) → topology-derived config; user Nix overlays via module merge; golden = merged truth. | AGENTS.md boundary, topology-principle.md |
| R-06 | **Secrets via secrix**: age-encrypted at rest in-tree, decrypted to `/run` tmpfs on authorized hosts only; declare once, consume via `decrypted.path`; both user + host recipients required. | operations-runbooks.md, common-infra-strategies.md |
| R-07 | **Deployment product**: fleet exported via `github:Bargman-Tech/nixinate`; OpenCode-only support. Pipeline: build → test → validate → deploy. | promptdeploy-analysis, infrastructure-2-evaluation-model |
| R-08 | **Modularisation exists along ownership boundaries** — three tiers are already in the tree (see §4). Monolith is the default; extraction requires a stated boundary. | flake.nix cluster-box/denton-glasses/LLM-CORE blocks |
| R-09 | Documentation describes **current state**; plans live in separate docs (`opencode/plans/`); archived material must not read as active guidance. | strategic_planning_prompt.md:49-53 (enforced this revision) |
| R-10 | **Standard deployment doctrine (user, 2026-10-05):** this repo deploys **all** systems, automatically, eventually. Every system's flake input is **registered in this `flake.nix`** — mandatory. This repo defines the actual state of the machine; **an unregistered configuration is never switched.** Source may live elsewhere; deployment authority does not. | User ruling 2026-10-05 |
| R-11 | **Enterprise orchestration target (user, 2026-10-05):** break out of the mono-repo into a clearly defined machine-orchestration design — toolkit repos (`lib`, `LLM-CORE`, `github-ci`) + clean per-machine config repos (own goldens, own `topology.json`, own llm-fleet JSONs, exported via **custom flake schema**) + this repo as **parent orchestrator** (register → validate → deploy). The parent validates *its own evaluation* against the consumed machine's schema-exported JSON — **without violating the flake boundary**. Service definitions port out slowly over time. | User spec 2026-10-05 |

**F-20 (spec gap):** the grand-vision vocabulary (netrunner, fabrication forge,
siloed/proprietary split) exists only in repo docs, not in the shared notes.
**F-21: RESOLVED (2026-10-05)** — the monolith-vs-modular tension is resolved by
R-10/R-11: the monolith becomes the **orchestrator** (deployment authority,
registration, validation); source splits into enterprise repos. "Monolithic
codebases embraced" holds for the orchestration layer.
**F-22: RESOLVED BY DESIGN (2026-10-05)** — the Flake Schemas doctrine now has
its purpose: custom flake schemas are the **contract mechanism** by which machine
repos export their truth (goldens, topology, llm-fleet JSON) across the flake
boundary for parent-side validation. Implementation follows in the `lib` toolkit.
**F-23 (contradiction):** shared principles say "never `nix flake update`" while
`operations-runbooks.md` and `gitea-customization-options.md` show `nix flake update` commands.

---

## 2. Workflow Tracks — Completed & Underway

### 2.1 COMPLETED (validated against goldens / live)

| Track | Outcome | Evidence |
|---|---|---|
| **overlord-II planar topology** | Two-layer JSON→generator architecture live fleetwide; `topology-derive.nix` archived (archive removed 2026-11-11, mayo-split dead-code prune); B1–B5 closed (B5 backup validated on 4 machines) | AGENTS.md Current Issues 2026-11-12; `mayo:lib/ketchup/mktopology.nix` |
| **Fabrication Forge / Gitea unification** | Gitea canonical forge: multi-domain + reverse-proxy auth → LDAP/form auth; fleet PostgreSQL; `fabrication-forge` branding; **gitolite retired** (`git-ssh.nix` owns `git@` on WG :22) | documentation/gitea-fabrication-forge.md; git log 2026-10-01 |
| **In-house binary cache** | Signed harmonia on remote-builder:5001 (ex-nix-serve, 2026-11-16), TLS `cache.johnbargman.net`, wired into flake + fleet substituters | services/nix-cache-serve.nix; flake.nix:5-12 |
| **Backup / offsite replication** | `genBackup` + `topology.backup` on gaming-host-1, LINDA, local-nas, terminal-zero; B2/rclone offsite on local-nas | topology/*.json `backup` keys; `mayo:lib/mayo/rclone-target.nix` |
| **Monitoring Phase 1** | All dashboards generative (genDashboard + inventory); no static dashboard JSON | documentation/monitoring-automation.md |
| **AI stack (live)** | Ollama on LINDA + pillar-of-autum, LiteLLM gateway on alpha-three; vLLM **undeployed** (migration executed then reversed) | machines/alpha-three/default.nix backends |
| **Assimilator-probe proven** | pillar-of-autum Phases 1–3 complete (probe → verified install → NVMe); first proven assimilation | documentation/planning-pillar-of-autum.md |
| **CI pipeline** | Generated workflow, auto-derived build matrices, security scan (Gitleaks + plaintext + hardcoded-IP) | `nix-github-ci` input (D-12) + `flake.nix` `ci` binding; documentation/ci-readme.md |
| **Documentation QA (this revision)** | 2026-10-05 refresh: stale claims corrected; archive established; this LDR | git 70a7f89 + this revision |

### 2.2 UNDERWAY

| Track | State | Next gate |
|---|---|---|
| **PR #24 `web-updates`** | CI in flight (Gitea branding, PostgreSQL migration, gitolite retirement, B2 backup targets); assumed complete for docs purposes | Green CI → merge decision (secrets confirmed age/secrix — see F-15) |
| **Enterprise orchestration split (P1–P5)** | **MASTER TRACK (user spec, 2026-10-05):** mono-repo → enterprise machine-orchestration design. Toolkit repos (`lib`, `LLM-CORE`, `github-ci`) + clean machine repos (own goldens/topology/llm-fleet via custom flake schema) + parent as standard deployment. §4.4. **Sequencing amended (D-08, 2026-11-04):** P2 (gaming-host-1 extraction) is the **primary aim** and *proves* the P1 split as it advances — extraction-driven, not design-first. | P2: gaming-host-1 extraction (plan phases 0–3); P1 schema contract emerges from it |
| **gaming-host-1 pivot → machine repo** | **PRIMARY TRACK (user, 2026-11-04):** boundary work of gaming-host-1 is the primary aim — the ketchup/mayo/llm-fleet demarkation is **proven by extraction**, not designed first. First extraction (D-02) into `mecha-team-zero/gaming-host-1` (GitLab only, user decision 2026-11-04); staging/production actualisation per D-08. Working document: `opencode/plans/mayo-split-PLAN.md` | Plan Step 1 gate: extracted config deploys (parent `extendModules` + golden parity) |
| **Documentation QA review** | This document + archive | D-01/D-05/D-06 remain open |
| **Backup/offsite formalisation** | Replication live but no restore-test procedure fleet-wide (F-08) | User decision D-05 |

### 2.3 FUTURE / DEFERRED (the spec ahead)

| Track | Priority signal | Notes |
|---|---|---|
| **Architecture modularisation into standalone flakes** | **NEW — this session's mandate** | §4 below; **first extraction: gaming-host-1 → game-server-1 (D-02)** |
| **overlord-iii — genWireguard client migration** | Architectural closure | 16 machines on `enable-wg-topology.nix`; hub side already generated |
| **Monitoring Phase 2 — scrape generation** | Additive-only design already written | Root of AI-stack monitoring gaps (F-12) |
| **CI velocity / runner capacity** | Pain every PR (F-06…F-09) | 2 x86 slots, starved aarch64, near-OOM validation, store growth |
| **Game-server shared base module** | Subsumed by the game-server-1 extraction (D-02) | Shared notes future project; game servers currently disabled |
| **Host-key doctrine hardening** | Deferred by user ruling (D-04, 2026-10-05) | Re-key pillar-of-autum + ARM Stage 3 reconciliation in the **next hardening phase** |
| **Phase C1 (ketchup/mayo split), C2 (GH runner module)** | Deferred by design | AGENTS.md Phase C |
| **pillar-of-autum Phase 4 remainder, Phase 5 (OpenVINO/NPU)** | Low priority | Bootloader migration, iGPU validation, NPU research |
| **LLM-CORE extraction (opencode side)** | External track | overall-plan.md:448-470 |

---

### 2.4 ACTIVE — Economic fold-down (2026-11-28, D-13)

**Trigger:** economic conditions; fold the homelab to the minimal seed required
for transit. The frozen reference is `jb/phase-C` @ `a555af0`; documentation was
merged to `main`, and decommissioning proceeds on `folddown/decommission`. All
prior tracks are paused or suspended.

| Item | Ruling |
|---|---|
| Minimal set | `pillar-of-autum` + `display-1` + `cortex-alpha` + `terminal-zero` |
| Heavy compute | `LINDA` — primary compute and last-stand virtualiser (on demand) |
| Local web gateway | `pillar-of-autum` — all non-inference roles; paired with `remote-worker` |
| LAN gateway | `cortex-alpha` — router/NAT/DHCP/DNS/WG; mobile-data WAN fallback |
| Live pair | `remote-worker` primary; `pillar-of-autum` fallback local nginx gateway |
| Monitoring | **`pillar-of-autum`** — Prometheus `:8080`, Grafana `:3101`; reduced scrape set |
| Telemetry copy | **Done 2026-11-29** — TSDB copied to pillar; local-nas off |
| LiteLLM | Pillar `:4000`; **DB/Prisma disabled by user decision** |
| Grafana auth | **LDAP + local file-provider admin deployed 2026-11-29; LDAP login verified** |
| Local-nas | **powered down and dormant (D-20)**; full retention except Gitea/Nextcloud data (D-19); disks intact |
| Nextcloud | **retired**; local-nas copy expendable (D-19); B2 retained (paid up) |
| Gitea / LDAP | **LDAP stays `cortex-alpha`; local-nas Gitea data expendable and not a black-box blocker (D-19)** |
| Remote cache/runners | **retained medium priority** (`remote-builder`) |
| Retained systems | `LINDA`, `terminal-zero`, `terminal-nx-01`, `display-1`, `print-controller` (standby) |
| Onsite active | `cortex-alpha`, `pillar-of-autum`, `LINDA`, `display-1`, `display-2`, `terminal-zero`, `terminal-nx-01`, `print-controller`, `arm-builder` |
| Offsite active | `remote-worker`, `remote-builder`; `cluster-box` external/unmanaged |
| Dormant/powered down | `local-nas` (off), `alpha-one` (off), `alpha-three` (off), `gaming-host-1` (retired; powered off), `alpha-two`, `storage-array`, `display-0` (off) |
| Release/mothball | `alpha-three` **released/dormant**; `gaming-host-1` **retired/powered off**, DNS/backup confirmation pending; `alpha-one` mothballed in-tree; `arm-builder` **cold-restorable after display-1 final image** (D-21) |
| Agent surface | **OpenCode Web UI**; `zeroclaw` retired |
| TLS/ACME | **secrix DNS-01 ACME on every system** |
| WireGuard | All keys/peers retained; cortex hub restores known peers (D-18) |
| Low-power/bandwidth | design requirement for local systems |
| Client sites | contractual advisory pending; scope untouched |
| `hyperhyper` | viable near future |

Doctrine, service matrix, and open decisions O-1…O-14:
`documentation/folddown-and-transit.md`.

## 3. Known Faults Register — FOR USER REVIEW

Severity: **critical / major / minor**. Status: **open** (needs user call or work),
**decided-deferred** (accepted, parked), **resolved** (fixed this revision).

### Critical / methodology

| ID | Fault | Sev | Status |
|---|---|---|---|
| F-01 | Two contradictory "active" x86 deployment guides existed (x86-bootstrap Stage 3 commits the probe's transient host key as identity; assimilator doc declares this "architecturally wrong") | critical | **resolved this revision** — x86-bootstrap guide archived; assimilator is the sole authority |
| F-02 | **pillar-of-autum's actual deployment used the void practice** — probe host key committed as device identity ("archived from probe, Stage 3"); no out-of-band fingerprint verification recorded | major | **decided-deferred (D-04)** — machine works; re-key in the **next hardening phase** |
| F-03 | **ARM deployment flow still uses host-key extraction** (Stage 3 pulls bootstrap host key, private key over SSH to /tmp) — same class of practice the x86 correction forbade | major | **decided-deferred (D-04)** — reconcile in the next hardening phase |

### Major — infrastructure & operations

| ID | Fault | Sev | Status |
|---|---|---|---|
| F-06 | PR CI wall-clock 3–5.5h; exactly 2 runner instances documented for x86 builds | major | open |
| F-07 | LINDA cold-cache builds ~6h (12h job timeout) — standing constraint | major | open |
| F-08 | No backup restore-test procedure fleet-wide | major | **decided-accepted (D-05, 2026-10-05)** — posture is **by design**; no drill mandate at this time |
| F-09 | MinIO backup bucket retains ALL history (46 files / 743 GB vs source 8 files / 163 GB) | major | **resolved — BY DESIGN (D-05)**: upload costs minimal; unlimited retention intentional; deletion is **manual** |
| F-10 | **Gitea settings are not covered by golden tests** (`dump-config` doesn't serialize `services.gitea.settings`) — validated only by `nixos-rebuild build` | major | decided-accepted |
| F-11 | **cluster-box MAX_QUEUE decision open since 2026-09-19** — MAX_QUEUE=512 with NUM_PARALLEL=1 allows ~256h queue vs 1h LiteLLM timeout | major | **routed (D-06)** — recorded in **Malayalam** `documents/known-issues.md` §7 with recommendation; dlyon to action independently (short-term horizon) |
| F-12 | Monitoring Phase 2 unimplemented; pillar-of-autum scrape target missing (dashboard already generated); 4 stale smartctl targets pinned as legacy | major | decided-deferred |
| F-13 | genWireguard client migration pending (overlord-iii) — 16 machines on legacy module | major | decided-deferred |
| F-14 | AI stack end-to-end gates open: gateway harness completion never recorded; near-128K memory measurement never done | major | open |
| F-15 | **PR #24 secrets** — `b2_master_sync_token` + `rclone-b2-config-file` confirmed **age/secrix encrypted** (watch-item closed). `b2_master_sync_token` is **held in reserve with intent** — not an orphan (D-07) | major | **resolved (D-07)** — recorded in operations-runbooks secrets inventory |
| F-16 | Identity risks on Gitea/LDAP: DB-backed auth sources reconciled by oneshot (not immutable); directory empty until `inetOrgPerson` provisioned ("login works for nobody"); anonymous LDAP search by directory policy | major | open |
| F-17 | CI validation near-OOM on runner (15.8 GB / 94% RAM peak, 1.0 GB min free, 16 GB runners) | major | open |
| F-18 | `/nix` store growth 0.5–5 GB per successful run; disk hits min-free in ~20 runs without GC | major | open |
| F-19 | aarch64 runner starvation — print-controller queues 2h+ for a ~2min build (real but previously unrecorded) | major | open |

### Minor

| ID | Fault | Sev | Status |
|---|---|---|---|
| F-20–F-23 | Spec gaps/contradictions (vision vocabulary, monolith-vs-flake, Flake Schemas, `nix flake update` policy) — see §1 | minor-major | **open (D-01, D-02, D-03)** |
| F-24 | Key-encryption flag policy drift: `--all-users` vs `-u John88 -s <host>` patterns documented inconsistently across 5 files | minor | open |
| F-25 | Gitea tmpfiles `Z ${stateDir}/custom` recursive chown vs branding symlinks — unverified | minor | open |
| F-26 | `fabrication-forge.com` DNS A-record manual step never closed out in docs | minor | open |
| F-27 | pillar-of-autum: GRUB→systemd-boot deferred; Vulkan iGPU offload validation pending deploy+reboot | minor | decided-deferred |
| F-28 | Prometheus alerting rules never implemented (KV-cache, queue depth, GPU temp, gateway health) | minor | decided-deferred |
| F-29 | Laguna GGUF→HF conversion deferred (needs dlyon/Malayalam coordination) | minor | decided-deferred |
| F-30 | ARM workflow stale branch reference (`jb/overlord-I`); pillar-of-autum.md double "## 6." numbering | minor | resolved this revision where touched; ARM branch ref remains |
| F-31 | `gitea-customization-options.md` §7.1 "goldens blocked" claim; gaming-host-1 stale backup JSON; `topology/cortex-alpha.nix` ref; ai-inference-findings hybrid-layout target | minor | **resolved this revision** |
| F-32 | Game-server module duplication (SteamCMD/user/firewall/tmpfiles ×5) | minor | decided-deferred (future base-module project) |
| F-33 | `topology/gaming-host-1.json` embeds `backup.configFile = "../secrets/rclone-config-file"` — a secret **path** inside the schema payload; wrong boundary for P1 schema contract | minor | **resolved (Step 3):** the tolerant `resolveBackupPaths` fallback is now the **single mayo implementation** (absent path → absolute string, deferred to the parent's secrix override; present path → `builtins.path` copy as before — proven inert by deep-equality over all 32 hosts). The *path-in-schema* design question remains P1 scope. |
| F-34 | **7 machine goldens are stale on `gh`/`glab`** — commit `213e030` added both to `environments/code.nix` (imported by alpha-one, alpha-two, alpha-three, LINDA, storage-array, terminal-nx-01, terminal-zero) without regenerating goldens; each differs by exactly 2 lines | major | **resolved (2026-11-11, user authorisation)** — all 7 regenerated after verifying each delta was exactly the two `gh`/`glab` addition lines (six machines: `gh-2.102.0`/`glab-1.99.0`; LINDA: `gh-2.97.0`/`glab-1.111.0` from its own nixpkgs); fleet sweep 20/20. Pre-existing status had been reproduced on a pristine `ce41010` worktree before any mayo-split change. |
| F-35 | ~~**Private mayo input needs credentials to fetch** — `mayo.url = git+https://github.com/Bargman-Tech/mayo.git` resolves on machines with local git credentials/netrc; nix has no `access-tokens` entry configured~~ | major | **resolved (2026-11-11)** — mayo made **public** (user ruling, the original intention), so the input fetches anonymously like any other github input; no CI `access-tokens`/netrc provisioning required. |

| F-36 | **Provider/subscription inventory is not recorded in-repo** — hosts, domains, mail, B2, API credits; costs cannot be audited from the tree | major | open — D-13; record in operations-runbooks |
| F-37 | **B2 is Nextcloud's primary object store** (`nextcloud-darthpjb`), not just an offsite copy; cancellation or loss of the bucket destroys Nextcloud data | critical | open — Gate 0: export + verify to `local-nas` before any B2 change |
| F-38 | **`cortex-alpha` is the WAN gateway + WireGuard hub**; retained by D-14, but needs a **mobile-data WAN** fallback for the worst case | critical | open — O-1 (mobile-data path) |
| F-39 | ~~Fallback computing unresolved~~ **resolved by D-14:** both `terminal-zero` (operator fallback) and `display-1` (minimal display) are retained | major | resolved — role split detail remains |
| F-40 | **Client-site contracts** (`csfinancialconsulting.com`, `csfincon.us`) unknown; `remote-worker` scope depends on advisory | major | open — O-6 |
| F-41 | **LINDA retention/capacity** — ~1.4 TB irreplaceable plus 0.24 TB VM estate stay on LINDA; duplicates to `local-nas`/B2 are required, but LINDA is no longer vacated | major | open — Gate 2 |
| F-42 | **`hyperhyper` is external to this flake** (100+ cores / 1 TB RAM); ownership and billing are not recorded | minor | open — O-5/O-8 |
| F-43 | **Prometheus/Grafana run on `local-nas`**, the highest-power storage host; monitoring must move before local-nas is mothballed | major | open — D-15, Gate 1 |
| F-44 | `services/prometheus.nix` hardcodes Grafana `http_addr = "10.88.127.3"`; moving the stack requires parameterising the listen address | major | open — implementation detail |
| F-45 | Prometheus keeps **`:8080`** (prior NAS port); LiteLLM must move to **`:4000`** (vhost/scrape updates) | major | resolved by D-17 |
| F-46 | Prometheus retention is **`0d` (unlimited)** with ~39,785 head series; measured 2026-11-28 at `/var/lib/prometheus2/data`: **2.4 GiB**, 23 blocks, WAL 209 MiB; pillar needs a retention/size cap or periodic export | major | open — O-12 |
| F-47 | `local-nas` holds historical Prometheus/Grafana telemetry; the black-box ruling requires preserving it in place; D-16 now copies it to pillar | major | resolved — D-16 |
| F-48 | **LiteLLM's PostgreSQL `litellm` database lives on `local-nas`** (`/bulk-storage/postgres`); sealing the black box without migrating it strands LiteLLM’s keys/spend logs | critical | **resolved** — DB/Prisma disabled by user; no migration required |
| F-49 | Gitea’s DB/repositories/LFS/SSH plane are on `local-nas`; moving to `remote-worker` needs capacity, LDAP reachability, and vhost/DNS cutover | major | **closed by D-19** — local-nas Gitea data expendable; migration not required for black box |
| F-50 | Prometheus keeps `:8080` (prior NAS port) while LiteLLM also used `:8080`; LiteLLM must move to `:4000` and all vhosts/scrapes updated | major | open — D-17 |
| F-51 | **WireGuard peer retention:** the hub has 19 active peers; peers and keys must survive releases/mothballs for restoration. Do not prune `topology/*.json` or key files | critical | open — D-18 |

**Superseded/moot:** vLLM-era pending items (Qwen3.8 CPU testing, Phase 6.3) — see `archive/`.

---

## 4. Architecture Boundaries — Enterprise Orchestration Design

**D-01 RESOLVED (user spec, 2026-10-05).** The boundary question is settled by
the target architecture itself: break out of the mono-repo into a clearly
defined **enterprise-grade nix machine-orchestration design** (R-11). The A/B/C
options discussion is closed — this design supersedes it.

### 4.1 The target stack (user spec, 2026-10-05)

| Repo | Role |
|---|---|
| `bargman-tech/mayo` | **Supporting toolkit (the mayo library)** — shared utilities + shared config surface; **defines the custom flake schema contract** (golden/topology/llm-fleet JSON export shape) used by machine repos and the parent alike |
| `bargman-tech/LLM-CORE` | Supporting toolkit — agent fleet generation (already extracted) |
| `bargman-tech/nix-github-ci` | **Supporting toolkit (realized 2026-11-12, D-12)** — CI generation engine (`lib.mkCi` + `ciLibrary` + workflow apps); fleet data injected by the consumer |
| `mecha-team-zero/gaming-host-1` (GitLab) | **Machine repo** — very clean minimal NixOS configuration. Carries **its own** golden tests, `topology.json`, and llm-fleet JSONs, exported as a **custom flake schema** |
| `bargman-tech/nixos-configuration` | **Parent project** — the standard deployment. Registers every machine's flake input, **validates its own evaluation** against the consumed machine's schema-exported JSON, deploys all systems |

### 4.2 The invariant and the variable

- **Invariant (R-10):** deployment authority is *here*. Every system's flake
  input is recorded in this `flake.nix`; this repo defines the machine's actual
  state; **no registration → no switch.** Automatically, eventually, all systems.
- **Variable:** where the *source* is maintained. Source may live in an
  independently maintained, freezable repo; its truth (goldens, topology,
  llm-fleet) travels with it through the schema.

### 4.3 Cross-flake validation without boundary violation

The golden discipline survives the flake boundary intact:

```
machine repo (e.g. gaming-host-1)                parent (nixos-configuration)
───────────────────────────────                  ────────────────────────────
nixosConfigurations.gaming-host-1 ─────────────► evaluate (parent's own evaluation)
schemas.truth = {                                  │
  goldens/gaming-host-1.json,                      │   compare eval
  topology.json,                            ─────► │   ⇄ schema-exported goldens
  llm-fleet.json                                   │
}  (defined by bargman-tech/mayo)                    ▼
                                            match  → state defined → deploy
                                            mismatch → BLOCK switch
```

- The parent consumes the machine's JSON **through the flake schema output** —
  never by reaching into the machine's tree. Flake boundary unviolated.
- The machine repo regenerates its goldens when *its* config changes
  (intentional-change discipline unchanged, just relocated).
- This is the purpose the Flake Schemas doctrine (R-04) always pointed at —
  schemas are the **contract mechanism**, defined once in `lib`, exported by
  machine repos, consumed by the parent (resolves F-22).

### 4.4 Migration programme

Phased, deliberate (Phase Discipline). Service definitions port out slowly.

| Phase | Work | Gate |
|---|---|---|
| **P1** | `bargman-tech/mayo` toolkit: custom schema definition + golden/topology validation utilities extracted from today's `lib/` (serialize-config, golden tooling, topology generators as needed) | schema contract approved; goldens still pass in-place |
| **P2** | **gaming-host-1 machine repo** (first extraction, D-02): minimal NixOS config + own `topology.json` + own goldens + llm-fleet JSON → schema export; parent registers input and validates | parent eval matches machine goldens; deploy path proven (Malayalam passthrough mechanics as prior art) |
| **P3** | `bargman-tech/github-ci` toolkit: CI generation ported out; per-machine repos get lean own CI where they maintain source | fleet CI still green; matrices still auto-derived from registration |
| **P4** | Subsequent machine repos follow (candidate order below) + **services slowly port out** to owning machine repos / `lib` | each machine: same validation gate |
| **P5** | Parent becomes pure orchestrator: registration, validation, deployment | AGENTS.md + development-guide rewritten to the design |

| Candidate | Target | Status |
|---|---|---|
| **gaming-host-1 → machine repo** (remote-dev + free-agent game server) | `mecha-team-zero/gaming-host-1` (GitLab) | **SELECTED — first extraction (D-02)** ✅ complete (mayo-split Gates A/B) |
| cluster-box | Malayalam (external) | already outside; remains the external-ownership variant of this pattern |
| Gitea / Fabrication Forge stack | service port-out (own repo or `lib`) | **P4 open — R-4b** (`phase4-portout-PLAN.md`) |
| AI stack (ollama/LiteLLM schema) | toolkit or machine-local | **P4 open — R-4c** |
| Monitoring (inventory + dashboards) | `lib` toolkit | **dashboards ✅ done 2026-11-12** (`mayo:lib/mayo/monitoring/`); inventory Phase 2 (scrape generation) remains |
| Backup/rclone-target | `lib` toolkit | **✅ done** (`mayo:lib/mayo/rclone-target.nix`) |
| Topology generators (`gen*`) | `lib` toolkit | **✅ done** (`mayo:lib/ketchup/`) |

### 4.5 Prior art and boundary hygiene

- **Malayalam/cluster-box** is the proven external-ownership variant: verbatim
  passthrough + `extendModules`/`mkForce` on deployment metadata only; contract
  in the Malayalam repo's `documents/architecture-passthrough.md`.
- The AGENTS.md Architecture Boundary (generator-vs-user-Nix) remains settled
  and moves with the topology generators into `lib` when they port (P4).
- Every machine repo carries a contract document (owner, freeze policy, schema
  version, handover items: WireGuard keys, secrix recipients, users).
- Golden regeneration authority follows the source: the machine repo regenerates
  its own goldens; the parent never edits them.

---

## 5. Documentation Remediation Register (R-F\*)

| ID | Action | Acceptance criteria | Status |
|---|---|---|---|
| R-F-01 | Archive superseded docs: `vllm-migration-plan.md`, `vllm-architecture.md`, `vllm-cpu-fix.md`, `ai-upgrades.md`, `x86-bootstrap-deployment-workflow.md`, `ci-build-metrics/` | `documentation/archive/README.md` lists all with reasons; no active doc presents them as guidance; cross-refs updated | **done** |
| R-F-02 | Fix stale claims: gaming-host-1 backup JSON, gitea-customization §7.1, `topology/cortex-alpha.nix` ref, ai-inference-findings target-layout banner | grep for stale strings returns only historical framings | **done** |
| R-F-03 | Record cluster-box unmanaged boundary in AGENTS.md Fleet Status | AGENTS.md names ownership, authority split, and lifecycle carve-outs | **done** |
| R-F-04 | Produce this LDR as the living spec/tracks/faults/boundaries record | User review completed; open decisions answered or explicitly deferred | **in progress — awaiting user** |
| R-F-05 | Resolve D-03 `nix flake update` policy in active docs | One rule stated in AGENTS.md and reflected in runbooks | **done** — per-input only, in AGENTS.md CRITICAL Constraints + operations-runbooks + gitea-customization note |
| R-F-06 | Fold unique x86-bootstrap build/discovery content into assimilator doc if anything remains unstated | assimilator doc self-sufficient; archive file untouched | pending review |
| R-F-07 | Fix ARM workflow stale branch ref + pillar-of-autum double §6 (F-30 remainders) | grep clean | **done** |
| R-F-08 | Document B2 secrets (`rclone-b2-config-file` wiring; `b2_master_sync_token` fate) in operations-runbooks | Secrets table complete; no orphans | **done** — Known Secrets Inventory table added (D-07: reserve with intent) |

---

## 6. Evidence Appendix (reproduction commands)

| Claim | Command | Observed |
|---|---|---|
| 21 machines, 3 dormant | `ls machines/ \| wc -l`; `flake.nix` `dormantConfigurations` | 21; alpha-two, storage-array, display-0 |
| 22 goldens | `ls goldens/ \| wc -l` | 22 (20 machines + ci.json + bargman-greeter-vm.json) |
| Backup keys live | `git grep -l '"backup"' origin/web-updates -- topology/` | gaming-host-1, LINDA, local-nas, terminal-zero |
| Cache operational | `grep substituters flake.nix configuration.nix`; `machines/remote-builder/default.nix` | cache.johnbargman.net wired, port 5001, TLS nginx |
| gitolite retired | `ls server_services/` | `git-ssh.nix` present, `gitolite.nix` absent (deleted 2026-10-01) |
| vLLM undeployed | `grep -rln vllm machines/` | (no matches) |
| genWireguard hub-only | `grep -n wireguard <mayo>/lib/ketchup/mktopology.nix` | conditional on `topology.wireguard` |
| enable-wg on 16 machines | `grep -rln enable-wg-topology machines/ \| wc -l` | 16 |
| B2 secrets age/secrix | `head -1 secrets/b2_master_sync_token secrets/rclone-b2-config-file` | `age-encryption.org/v1`, ssh-ed25519 recipients |
| b2_master_sync_token orphan | `grep -rn b2_master_sync_token .` | secrets/ file only |
| CI: 2 runner instances | `documentation/archive/ci-build-metrics-2026-08/README.md` | hate-filled-1/2 on remote-builder |

---

## 7. Close

**Version 2.0 — 2026-11-28.**
**Next action:** execute Gate 0 (preserve/verify), then Gate 1 (minimal set,
monitoring on pillar `:8080`, D-16 TSDB copy). Remaining open rulings: O-1
(mobile-data WAN), O-6 (client advisory), O-9 (low-power/data budgets). Golden
registration is deferred post-completion (N-2). See
`documentation/folddown-and-transit.md`.

### Decisions resolved (user rulings, 2026-10-05)

| ID | Ruling |
|---|---|
| **D-01** | **RESOLVED by the enterprise orchestration spec (§4).** Mono-repo → toolkit repos (`lib`, `LLM-CORE`, `github-ci`) + clean machine repos (own goldens/topology/llm-fleet exported via custom flake schema defined in `lib`) + this repo as parent/standard deployment. Parent validates its own evaluation against the consumed machine's schema JSON without violating the flake boundary. Services port out slowly. The A/B/C discussion is closed. |
| **D-02** | **gaming-host-1 is the first machine repo** (`mecha-team-zero/gaming-host-1`, GitLab) — remote-dev + free-agent game server, separately maintained, freezable. P2 of the master track. |
| **D-03** | **`nix flake update` per input only.** Wholesale update prohibited. Documented in AGENTS.md + runbooks. |
| **D-04** | **No re-keying now.** pillar-of-autum works; host-key doctrine (F-02/F-03) deferred to the **next hardening phase**. |
| **D-05** | **Backup posture is by design.** Upload costs minimal; unlimited retention intentional; deletion is **manual**. No restore-test mandate at this time. |
| **D-06** | **Routed to Malayalam documentation.** MAX_QUEUE analysis + recommendation recorded in Malayalam `documents/known-issues.md` §7; to be actioned independently on a short-term horizon. |
| **D-07** | **`b2_master_sync_token` is held in reserve with intent** — not an orphan. Do not delete. Recorded in operations-runbooks. |
| **D-08** | **Staging/Production doctrine (2026-11-04).** (1) **Machine flake = staging source of truth (development):** secrets/settings declared within the machine flake are the verbatim staging environment. Secret declarations are **bindings only** (name, service attachment, owner/mode) pointing at repo-local paths whose files are **absent** — no ciphertext, no placeholder encryption, no secret copies, no decryption anywhere in extraction work. Standalone eval failure from missing secrets is **accepted**. (2) **Master-control flake (NixOS-Configuration) = single source of truth for production:** parent `extendModules` overrides (secrix `encrypted.file` → parent ciphertext, `hostPubKey`, `defaultEncryptKeys`, nixinate metadata) are what a real deployment is. (3) **Master keyset confinement:** the master keyset (John88 key, host pubkeys, all production ciphertext incl. WG private keys) exists **only** in this repository, via secrix. (4) Virtualised/testing vs real configurations are separated by *which flake actualises them*. (5) **Structural guarantee:** secrix's app resolves `-u`/`-s` keymaps from its flake's own `nixosConfigurations`; the machine flake declares no `hostPubKey`/ciphertext → production sealing is impossible from the machine repo — tool-enforced, not discipline. Boundary work of gaming-host-1 is the primary aim; the ketchup/mayo/llm-fleet split is proven by extraction. (6) **Fleet identity aggregation (ruling 2026-11-09):** `programs.ssh.knownHosts` is public identity, not a secret — a child carries only its own identity, and the parent fulfils the fleet view via `extendModules` (`lib.mkForce (mkKnownHosts self.nixosConfigurations)`). This is the parent acting as registry aggregator, not a widening of secret actualisation. See `opencode/plans/mayo-split-PLAN.md`. |
| **D-09** | **Repository locations (2026-11-07; amended 2026-11-11).** gaming-host-1 child repo = `gitlab.com/mecha-team-zero/gaming-host-1` (private). Mayo lib (schema + shared config) = `github.com/Bargman-Tech/mayo` — **public since 2026-11-11** (the original intention, superseding the initial private creation) and licensed **AGPL-3.0-or-later** (`LICENSE` + repository-wide SPDX grant; `flake.nix` carries an SPDX header). Both created with initial README commits on `main`; local checkouts under `/speed-storage/bargman-tech/`. See `opencode/plans/mayo-split-PLAN.md` Repository Map. |
| **D-10** | **Shared topology engine (mayo-split Step 3, user rulings 2026-11-09 / complete 2026-11-10).** The topology engine — `mktopology`, `mkRegistry`, `mkHostsEntries`, all nine `gen*` generators, `validate`/`utils`, `rclone-target`, and the unified `mkKnownHosts` — lives **only** in `github.com/Bargman-Tech/mayo` and is consumed by both flakes as a **flake input** (`import "${mayo.lib}/…"`; modules via `self.inputs.mayo.lib`). **No repository vendors these files** — the child's `lib/` was deleted and the parent's copy removed (GATE C, goldens byte-identical fleet-wide). Mayo carries no inputs: each consumer supplies `lib` and the repo-relative seams (`topologyDir`, `repoRoot`, `pubKeyDir`). Scope rulings: extract as-is first; the wrapped API (C1 `topology_library.nix` façade) is sequenced after as Step 3b. Mayo is **public** since 2026-11-11 (D-09) — the input fetches anonymously, so the earlier private-fetch concern (F-35) is closed. See `opencode/plans/mayo-split-PLAN.md`. |
| **D-11** | **Structure assurance as nix flake checks (2026-11-11).** The structure-assurance methods are enforced as `checks."x86_64-linux"` in the consuming repos, not as documentation. Lint scripts live in **`mayo:lib/mayo/lints/`** (Mayo layer, reached via `mayoLib.lints.*` — mayo stays input-free; checks are wired where they bind): `layer-boundary` (Ketchup ↔ Mayo never import each other — split-readiness), `api-freeze` (consumers touch only `topology_library.nix` / `mayo_library.nix`; bare `${mayo.lib}` directory refs allowed), `anti-vendor` (mayo-owned files never reappear under `lib/` — D-10), `d08-lint` (machine repos: no ciphertext, no `age -d`, `secrets/` fileless, no root escapes — D-08). Eval-time asserts: `split-ready` (layer APIs resolve from consumer seams alone) and `known-hosts-identity` (D-08 clause 6: every wired machine holds the full canonical `mkKnownHosts` set; extras allowed; bootstrap/minimal/test/external machines excluded — `arm-bootstrap`, `beta-one`, `bargman-greeter-vm`, `cluster-box`, `x86-bootstrap`). **Execution semantics (critical):** `nix flake check` only *builds* its checks — a bare `writeShellApplication` check never runs its lint. All executable checks are `writeShellApplication` apps wrapped in `runCommand` (`mkLintCheck`) so violations fail the build; eval asserts use `throw` at evaluation. `checks.deadnix` was fixed accordingly; `golden-validation` remains app/CI-invoked (impure, cannot run sandboxed). Plan: `opencode/plans/structure-checks-PLAN.md`. |
| **D-12** | **Secret-Sauce boundary — CI extraction, dashboard extraction, orphan prune (user rulings 2026-11-12).** (1) The CI engine moves to a new **public** repo `github.com/Bargman-Tech/nix-github-ci` (`lib.mkCi` + `lib.ciLibrary` + `generate/validate-ci-workflow` apps), consumed gitlab-ci-style (`nix-github-ci.url` input → `lib.mkCi { … fleet = { exclusions, profileTarget, x86TimeoutMinutes, ipScanExcludes }; }` → app re-export). Fleet data (machine names, VPN range, timeouts) stays parent-side — forced by the public-repo demarkation; `goldens/ci.json` + `check-ci` remain parent-side golden tooling. (2) `genDashboard.nix` + `dashboard_templates/` extract to **mayo's Mayo layer** (`mayo:lib/mayo/monitoring/`), reached via `mayoLib.monitoring.{genDashboard,dashboards}`; `datasource` and the fleet presentation data (`workstationHosts`, `labelOverrides`) are injected from the parent (`services/prometheus.nix` + `lib/monitoring/inventory.nix`, which stays parent-side — it reads `self`); dashboard outputs proven byte-identical (9/9 sha256, same store path). (3) Orphan prune: `tests/topology/{mkRegistry,genNginx}.nix`, `tests/topology-validation.nix`, `tests/test-hub-of-hubs.nix`, `scripts/validate-topology.sh` (broken — probed 8 deleted files), `.github/workflows/ci.yml.example`. Mayo's `anti-vendor` list now also guards `ci_library.nix`/`mk-ci.nix` and the monitoring files. Plan: `opencode/plans/secret-sauce-PLAN.md`. |

| **D-13** | **Economic fold-down to the minimal seed (user rulings, 2026-11-28).** (1) **Freeze:** `jb/phase-C` @ `a555af0` is the last-known-good reference; documentation merged to `main`; decommissioning proceeds on `folddown/decommission`. No deploys, no `nix flake update`, no golden regeneration on the frozen revision. (2) **Target:** onsite–offsite pair `local-nas` // `remote-worker`; essential services migrate there or are retired. (3) **Nextcloud data is archived** with a duplicate on `local-nas`; Backblaze B2 is paid up and retained as the offsite copy. (4) **Remote cache/runners** (`remote-builder`) are late termination, ≥ 1 month. (5) **Final local shutdown:** `LINDA`, `terminal-nx-01`, `terminal-zero`, `cortex-alpha` (`alpha-one` already offline). (6) **Fallback computing:** adapt `terminal-zero` or upgrade `display-1` (O-2). (7) **Client sites** await contractual advisory (O-6). (8) **`hyperhyper` remains viable.** (9) **D-13.3/4/5/6 are amended by D-14/D-15/D-16/D-17:** `pillar-of-autum` is the local web gateway paired with `remote-worker`; `LINDA`, `terminal-zero`, and `cortex-alpha` are retained in the minimal set; **`terminal-nx-01` is retained high priority**; **`remote-builder` is retained medium priority**; monitoring moves to pillar with the TSDB copied; `local-nas` becomes the full-retention archive. Open sub-decisions O-1…O-14 and the service matrix live in `documentation/folddown-and-transit.md`. |
| **D-14** | **Minimal scenario and low-power mode (user rulings, 2026-11-28).** (1) **Worst-case minimum:** `pillar-of-autum` + `display-1` + `cortex-alpha` + `terminal-zero`; these must run a minimal scenario. (2) **Heavy processing and inference move to `LINDA`** as primary compute host and **last-stand primary virtualiser**; LINDA is retained (amending D-13.5). (3) **`pillar-of-autum` subsumes all non-inference service roles** and becomes the **primary local web gateway**, paired with `remote-worker`; one may later subsume the other (O-10). It does not subsume bulk storage/ZFS. (4) **`cortex-alpha` remains the LAN gateway router** (NAT/firewall, DHCP/DNS, WireGuard hub); a **mobile-data WAN** fallback may be required (O-1). (5) **`terminal-zero` and `display-1` are both retained** — operator fallback and minimal display respectively (amending D-13.6). (6) **Low-power and low-bandwidth operation** is a design requirement: LINDA on demand, no autostart model loads, pillar as gateway not inference, degraded-WAN tolerance, deferred syncs/renewals, and local console first. Full doctrine: `documentation/folddown-and-transit.md`. |
| **D-15** | **Monitoring reroute and local-nas black box (user ruling, 2026-11-28).** (1) Prometheus/Grafana move off `local-nas` to **`pillar-of-autum`** — recommended target; `remote-builder` is only a temporary fallback (24 GB free, late termination). (2) ~~Prometheus moves to `:9090` because LiteLLM owns `:8080`~~ **Superseded by D-17:** Prometheus keeps **`:8080`**; LiteLLM moves to **`:4000`**; Grafana stays `:3101`; the listen address must be parameterised (F-44). (3) Retention/size must be capped (F-46); the old TSDB stays on the black box unless O-13 rules a copy. (4) After backup integrity is verified, `local-nas` is **mothballed as a black box of data and telemetry** — powered down, disks/arrays retained, **not wiped or repurposed**. (5) Gitea/LDAP must be migrated or retired (O-4) before the black box is sealed — **resolved by D-17: Gitea → `remote-worker`, LDAP stays `cortex-alpha`.** **Amended by D-19: local-nas Gitea/Nextcloud data is expendable; Gitea migration is not a black-box blocker.** |
| **D-16** | **Telemetry copy to pillar (user ruling, 2026-11-28).** Once pillar has a Prometheus instance, **stop the local-nas Prometheus, copy `/var/lib/prometheus2/data` (2.4 GiB, 23 blocks; earliest 2026-11-12T18:00Z, latest 2026-11-28T02:08Z) to pillar, restore ownership, and start pillar Prometheus against the copied data**; verify block count and a historical query. Copy `/var/lib/grafana` (103 MiB) if Grafana state continuity is wanted; dashboards regenerate from Nix. The source stays on `local-nas` until verified. **LiteLLM DB/Prisma was subsequently disabled by user decision; no database migration.** |
| **D-17** | **Transfer and retention rulings (user, 2026-11-28).** (1) **LiteLLM database:** new PostgreSQL on `pillar-of-autum`. (2) **Gitea → `remote-worker`; LDAP stays `cortex-alpha`.** (3) **Prometheus keeps the prior NAS port `:8080`** with a **reduced scrape set**; **LiteLLM moves to `:4000`** (Open-WebUI `:8081`). (4) **All systems terminate TLS with secrix-backed DNS-01 ACME** per fleet protocol. (5) **Golden registration/regeneration is post-completion** (N-2); no early regeneration. (6) **Remote-worker scope is untouched** pending client advisory (O-6). (7) **Nextcloud is retired**; data archived. (8) **`terminal-nx-01` retained high priority; `print-controller` active in low-power standby.** (9) **`remote-builder` retained medium priority** (supersedes D-13.3). (10) **Remote-worker maintained as primary; fallback is subsumption into pillar as the general local nginx gateway.** (11) **`zeroclaw` retired in favour of OpenCode Web UI.** (12) **`local-nas` has FULL DATA RETENTION — system archival data**; never wipe/repurpose. (13) **`alpha-one` mothballed in-tree.** (14) **Core systems confirmed.** **LiteLLM DB/Prisma disabled by user decision; no database migration.** |
| **D-18** | **WireGuard restoration invariant (user, 2026-11-28).** All WireGuard keys and peer authorisations remain **valid for routing and restoration**. `cortex-alpha` remains the hub; as long as cortex DNS and outbound networking are active, the hub admits known peers so mothballed or released systems can be restored. **Do not prune peer entries, rotate keys, or delete `secrets/public_keys/wireguard/*` / `secrets/private_keys/wireguard/*`.** Current hub peer count: **19**. |
| **D-19** | **Local-nas Gitea/Nextcloud data expendable; near-future power-down (user, 2026-11-29).** Gitea and Nextcloud data held on `local-nas` **may be lost** and require **no migration, export, or verification** before sealing the black box. Gitea migration to `remote-worker` is **not required** for local-nas power-down; if the forge service is retained, it must be rebuilt/migrated separately. All other non-expendable local-nas archival data remains protected by D-17(12). The user intends to **power down `local-nas` in the near future**, after non-expendable data and monitoring cutover are verified. |
| **D-20** | **Local-nas powered down and dormant (user, 2026-11-29).** `local-nas` is powered down and moved to `dormantConfigurations`; machine config, topology, golden, and WireGuard peer/key remain in-tree (D-18). Re-activation requires explicit power-on and deployment. `local-nas` is no longer an active scrape target. |
| **D-21** | **Display-1 display/console-only; final image; arm-builder cold-retained (user, 2026-11-30).** `display-1` is retained solely as the minimal display/console and is **not** an aarch64 builder. Package additions use `nix-shell`/`nix-env` through public caches until `arm-builder` is restored. The display stack is two vertically tiled windows: LibreWolf on Grafana `fleet-cpu-disk-light`, and VLC playing the prefetched `/nix/store/6vwr7r6ia9l504j51psgapji79k3q0k3-video-mix` directory. The current configuration is frozen as the **last working image**; build/archive it during `arm-builder`’s final build wave, validate it on display-1, then release `arm-builder` from active duty. Retain arm-builder config, image/closure, and keys as a **cold-restorable** aarch64 builder; no further display-1 image rebuilds are expected. |

### Open questions (non-blocking, design detail for P1/P2)

| ID | Question |
|---|---|
| Q-01 | ~~Machine repo naming: `bargman-tech/gaming-host-1` (matches the spec list) vs `game-server-1` (the pivot name)?~~ **ANSWERED (D-09, 2026-11-07):** `mecha-team-zero/gaming-host-1` (GitLab); mayo lib = `bargman-tech/mayo` (GitHub). Machine rename itself remains a separate, later decision. |
| Q-02 | Schema contract scope in `lib`: goldens + topology + llm-fleet only, or also monitoring/backup declarations? |
| Q-03 | ~~During migration, does gaming-host-1 keep parent-side golden coverage until P2 completes (recommended — continuous validation), or drop it at extraction?~~ **ANSWERED (D-08, 2026-11-04):** parent-side golden coverage retained until extraction is proven; **regeneration forbidden** — any golden diff is an extraction bug. |
| Q-04 | ~~`github-ci` toolkit: extract `ci.nix` as-is first, or redesign the workflow shape while extracting?~~ **ANSWERED (D-12, 2026-11-12):** third path taken — generic engine extracted verbatim (`ci_library`) with `ci.nix` parameterized at the fleet seams only (`fleet = { exclusions, profileTarget, x86TimeoutMinutes, ipScanExcludes }`); workflow shape unchanged, `goldens/ci.json` byte-identical. |
