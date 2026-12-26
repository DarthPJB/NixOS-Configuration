# AGENTS.md

**Scope:** Build philosophy, constraints, critical rules, common tasks.
**Not scope:** Repository structure (see documentation/development-guide.md),
project planning (see opencode/plans/), deployments (see documentation/operations-runbooks.md).
**Spec, tracks, faults, boundaries:** See documentation/LDR-001-fleet-spec-and-boundaries.md
(living decision record — open decisions gate remediation).
**Topology architecture:** See documentation/topology-architecture.md for the generator diagram and data flow.
**Topology principle:** See documentation/topology-principle.md for the canonical architecture principle.
**LINDA Windows gaming VM / GPU passthrough:** See documentation/linda-windows-gaming-vm.md
(architecture, recreation doctrine, backup strategy) and the living plan at
opencode/plans/windows-gpu-passthrough-PLAN.md.

> ## FLEET FOLD-DOWN — 2026-11-28 (LDR-001 D-13/D-14/D-15)
>
> Economic fold-down is **ACTIVE**. `jb/phase-C` @ `a555af0` is the **frozen
> last-known-good** reference; its documentation was merged to `main`, and all
> decommissioning proceeds on `folddown/decommission`. **No deploys, no
> `nix flake update`, no golden regeneration** on the frozen revision.
>
> **Minimal scenario:** `pillar-of-autum` + `display-1` + `cortex-alpha` +
> `terminal-zero`. `LINDA` is the **primary compute host and last-stand
> virtualiser** (on demand); `remote-worker` is primary with `pillar-of-autum`
> as fallback. `pillar-of-autum` is the local web gateway; `cortex-alpha`
> remains the LAN router with a mobile-data WAN fallback. **`terminal-nx-01` is
> retained high priority**, `remote-builder` is retained medium, and the
> printer stays in low-power standby. Nextcloud is **retired** (data archived);
> Gitea moves to `remote-worker`, LDAP stays on `cortex-alpha`; `zeroclaw` is
> retired for OpenCode Web UI. **Prometheus keeps `:8080`, Grafana `:3101`;
> LiteLLM moves to `:4000`; the 2.4 GiB TSDB is copied to pillar** (D-16).
> `local-nas` becomes a powered-down **full-retention system archive** after
> verification. **All WireGuard keys/peers stay valid** (D-18). Low-power/
> low-bandwidth operation is a design requirement. Doctrine and open decisions:
> `documentation/folddown-and-transit.md`. Current plans (`phase4-portout`,
> Windows GPU passthrough, Fabrication Forge) are **PAUSED**.

## Current Issues — 2026-11-28 (fold-down)

**Fold-down supersedes the Phase 4 frontier.** The target is the minimal seed,
not further extraction. The four-system minimum is `pillar-of-autum` +
`display-1` + `cortex-alpha` + `terminal-zero`; heavy compute moves to `LINDA`;
`pillar-of-autum` is the local web gateway; `cortex-alpha` stays the LAN router.
Everything else is archived, powered down, or late-terminated. Open decisions
O-1…O-14 in `documentation/folddown-and-transit.md` gate the order.


**Boundary program COMPLETE.** The mayo split (`opencode/plans/mayo-split-PLAN.md`,
Gates A/B/C/3b) and the secret-sauce phase (`opencode/plans/secret-sauce-PLAN.md`,
R1–R3) are done and merged: the shared engines live in public library repos —
**mayo** (Ketchup/Mayo layers) and **nix-github-ci** (CI engine) — the parent
holds only Secret-Sauce, and the D-10/D-11/D-12 structure checks enforce it.
LDR-001 D-01…D-12 all resolved.

**PAUSED — Phase 4** — machine-repo roll-out + service port-outs
(LDR-001 §4.4 P4→P5). Run document: `opencode/plans/phase4-portout-PLAN.md`
(open rulings R-4a…R-4e are deferred). Standing tracks alongside it —
Fabrication Forge / Gitea (`documentation/gitea-fabrication-forge.md`),
backup/offsite (topology `backup` keys + B2 replication), and the deferred
overlord-iii client-side WireGuard migration — are **suspended** by the
fold-down.

**PAUSED — LINDA Windows GPU passthrough restoration:** the
`win-11-gaming-base` VM (GTX 1050 + ASMedia USB passthrough, Looking Glass,
Scream) is being restored using the prior working stack — fully declarative
(NixOS br0 networking + NixVirt domain/networks, NOT the platonic VMs
wrapper), with the VM estate backed up to B2 before any mutation. Host layer
complete on `feat/linda-vfio-br0`; Phases 3–5 (reboot, physical checks,
Windows bring-up) are user-manual. All findings, rulings, and evidence:
`opencode/plans/windows-gpu-passthrough-PLAN.md`.

**KNOWN ISSUE — cache-serve 504s (remote-builder, 2026-11-16, no ruling):**
`nix-serve` NAR downloads via `cache.johnbargman.net` regularly stall/fail with
**HTTP 504** (cortex-alpha nginx `proxy_read_timeout` 60 s) while requests
queue behind 5 saturated Starman workers over a bandwidth-limited WG uplink.
Queued serving is by design; the timeout misreads queue depth as upstream
death. **Diagnosed, NOT rectified** — user ruling: mark known issue only;
remediation options (workers / timeouts / keepalive / X-Accel) are open in the
diagnosis record: `opencode/plans/deploy-validation-2026-11-12.md`
("Diagnosis — cache serve failures"). remote-builder was **deployed
2026-11-16** (user authority) — split-horizon DNS is by design: external
clients terminate TLS on remote-builder's nginx/ACME, internal clients on
cortex-alpha. **Remediation landed 2026-11-16 (user-ordered):** `nix-serve`
→ **harmonia** in `services/nix-cache-serve.nix` (async Rust — no
fork-per-request, no Prefork workers). **Deployed 2026-11-19 and
probe-validated** (metadata 0.09 s vs 35 s; a formerly-504ing NAR streams in
0.59 s; zero fork children live). Known issue stays OPEN until the user
validates the original parallel-fetch failure scenario manually.

### Architecture Boundary — READ THIS FIRST

The two-layer topology architecture enforces a strict boundary.
**This boundary must never be violated by any agent, reviewer, or code change.**

```
topology/<machine>.json  ──→  gen*.nix generators  ──→  topology-derived config
  (source of truth)              (topology-derived)       (vhost names, listen
                                                          addrs, proxy_to, acme,
                                                          forceSSL, addSSL,
                                                          proxyWebsockets, proxy
                                                          headers, static roots,
                                                          return codes, defaults)
                                                              │
machines/<machine>/default.nix  ──→  user Nix config  ───────┤
services/*.nix                                             (flake-input packages,
environments/*.nix                                          overlays, extraModules,
                                                           user-specific extras)
                                                              │
                                                   NixOS module merge
                                                              ↓
                                                        final config
                                                              ↓
                                                   golden = ground truth
```

**The generator produces ONLY topology-derived fields.**  `genNginx.nix` emits
the complete topology-derived vhost surface: forceSSL, addSSL, enableACME,
useACMEHost, listenAddresses, proxyWebsockets, proxy headers, static roots,
return codes, and default vhost flags — all driven by `topology/<machine>.json`.
Anything that cannot be expressed in topology JSON (flake-input packages such as
carmelsite, module overlays, user extras) comes from the machine's Nix
configuration and is merged via the NixOS module system.

**The golden is the MERGED result of both sources.**  When a generator is
wired, it replaces the topology-derived portion of the config.  The machine
config remains unchanged.  The combined output MUST match the golden.

**Any agent that claims a generator is "missing features" that originate
from user configuration has fundamentally misunderstood the architecture.**

### Staging/Production Doctrine — READ THIS TOO (LDR-001 D-08)

**This is a second hard boundary: the secret/settings actualisation boundary.**

- **Machine flake = staging source of truth (development).** Secret
  declarations are *bindings only* (name, service attachment, owner/mode)
  pointing at repo-local paths whose files are **absent**. NO ciphertext, NO
  placeholder encryption, NO secret file copies, NO decryption — anywhere.
  Standalone eval failure from missing secrets is **accepted and expected**.
- **Master-control flake (this repo) = single source of truth for
  production.** Parent `extendModules` overrides (secrix `encrypted.file` →
  parent ciphertext paths, `hostPubKey`, `defaultEncryptKeys`, nixinate
  deploy metadata) are what a real deployment IS.
- **Master keyset confinement:** the master keyset (John88 key, host pubkeys,
  all production ciphertext including WG private keys) exists **only** in
  this repository, via secrix. This is structurally enforced: secrix's app
  resolves encryption keymaps from its flake's own `nixosConfigurations` —
  a machine repo without `hostPubKey`/ciphertext cannot seal production
  secrets, tool-side.
- Virtualised/testing vs real configurations are separated by **which flake
  actualises them**, not by forked configs.
- Golden policy during extraction: parent-side goldens retained; **regeneration
  forbidden** — a golden diff is an extraction bug, never a golden problem.

Active phase: `opencode/plans/phase4-portout-PLAN.md` — P4 machine-repo
roll-out + service port-outs (LDR-001 §4.4), with open rulings R-4a…R-4e.
The boundary work it builds on is **complete**: gaming-host-1 →
`gitlab.com/mecha-team-zero/gaming-host-1` (child); mayo →
`github.com/Bargman-Tech/mayo` (Ketchup/Mayo layers); nix-github-ci →
`github.com/Bargman-Tech/nix-github-ci` (CI engine). Flake inputs are the
contract points; the parent consumes each child flake and overrides
production secrets. Prior phases: `mayo-split-PLAN.md` (A/B/C/3b ✅),
`secret-sauce-PLAN.md` (R1–R3 ✅).

### Phase B — Core Tasks (blocks completion)

**B4. Wire the two-layer topology architecture into machine configs.**
**COMPLETED.** The `mktopology` function (`mayo:lib/ketchup/mktopology.nix`) wires
`genFirewall`, `genDns`, `genNginx`, `genBackup`, and `genWireguard` (hub-only,
conditional on `topology.wireguard`) into machine configs at the flake level.
Client-side WireGuard still comes from `modules/enable-wg-topology.nix`;
migration of clients is the deferred overlord-iii work.

**B5. Wire backup topology pipeline into a module.**
**COMPLETED.** `genBackup.nix` is wired into `mktopology.nix` and activates
conditionally on `topology.backup` keys. The pipeline is **validated in
production**: `topology.backup` keys exist on gaming-host-1, LINDA, local-nas,
and terminal-zero (B2/rclone offsite replication via `mayo:lib/mayo/rclone-target.nix`).

### Phase B — Actionable Pending Review

**B1. Cortex-alpha hardcoded IP addresses.**
**RESOLVED.** `genNetwork.nix` now derives interface addresses from topology
coordinates for hub machines. Hardcoded IP removed from `machines/cortex-alpha/default.nix`.
Validated against golden — all machines pass.

**B2. Remote-worker ad-hoc nginx config.**
**BY DESIGN.** Webroot is set in user Nix config; only topology is defined in JSON.
Carmelsite vhosts remain in `extraModules` because they reference a flake input package
(`carmelsite.packages.x86_64-linux.default`) — not a path resolvable from topology JSON.

**B3. Prometheus unlimited retention — no disk monitoring.**
**BY DESIGN.** This is a black box recorder. Unlimited retention is intentional.
`retentionTime = "0d"` stays.

### Phase C — Deferred

**C1. Ketchup/Secret-Sauce/Mayo library split.**
**RESOLVED (2026-11-11, mayo-split Step 3b).** The shared library
(`github.com/Bargman-Tech/mayo`) is split into layers per the demarkation
ruling: **Ketchup** = topology + host management (`lib/ketchup/` with the
`topology_library.nix` clean API), **Mayo** = system configuration helpers +
other library assets (`lib/mayo/` with `mayo_library.nix`, including the golden
tooling). Secret-Sauce stays parent-side. The layers never import each other,
so the eventual repo separation is a directory move — deferred per user ruling
("it can wait").

**C2. GitHub runner custom module.**
Phase 2 goal from overlord-II plan. Not started. Deferred.

---

## Build Philosophy

This is professional netrunner infrastructure, not a hobby project.
Every decision flows from these principles.

### Correctness Over Speed
Build-speed is valuable, but irrelevant if the build fails or the output is
corrupt. The ONLY correct build is a build that completes. If evaluation takes
four hours, that is acceptable — provided it *guarantees* correctness.

### Closed-System Build Environment
All builds run on **self-hosted runners** within our own environment.
GitHub-hosted runners are inherently insecure and not acceptable for
proprietary work. Bargman-Tech production infrastructure will be siloed in
closed infrastructure. GitHub is used only for public-facing projects.

### No Implicit Third-Party Intermediaries
Third-party build caching, acceleration, or relay services that have access to
source code or build artifacts must be explicitly reviewed and approved.
Default-on caching (e.g., DetSys "magic nix cache") that may exfiltrate code
is not acceptable without conscious authorization. Builds must complete from
source within our controlled environment unless a specific exception is granted.

**In-House Binary Cache: OPERATIONAL.** `services/nix-cache-serve.nix` runs
signed `nix-serve` on remote-builder (port 5001, TLS at `cache.johnbargman.net`),
wired into `flake.nix` `nixConfig.extra-substituters` and fleet
`trusted-substituters`. Approved third-party inputs in `nixConfig`: FlakeHub
(flake inputs) and `install.determinate.systems` (Determinate Nix artifacts).
No other third-party cache is configured in CI. See `documentation/ci-readme.md`.

### Golden Tests Are Ground Truth
Golden tests represent the canonical correct state. If a golden test fails,
the code is wrong — never the golden. Regeneration is only for intentional
configuration changes, never for refactoring. Deployments are blocked on
golden mismatch. See golden test section for operational details.

### Simplicity Over Cleverness
Embrace simplicity. Reject unnecessary complexity. If a Nix expression requires
three paragraphs to explain, it needs rewriting. The topology engine,
transformers, and generators exist to *reduce* cognitive load, not to
demonstrate language prowess.

### Phase Discipline
Development proceeds in phases. Each phase builds on the previous. Do not
jump ahead. Complete the current phase before beginning the next. WIP code
is dead code until wired into a machine's config and validated against golden.

---

## Fleet Status

**21 machine directories** in `machines/`, of which **3 are dormant** (alpha-two,
storage-array, display-0 — preserved in `flake.nix` `dormantConfigurations` for
goldens, excluded from `nixosConfigurations` to prevent accidental deployment).
**22 golden files** in `goldens/`: 20 machine goldens (x86-bootstrap has none)
plus `ci.json` and `bargman-greeter-vm.json`.
**Fold-down state (2026-11-28, D-13/D-14/D-15/D-16/D-17/D-18):** minimal set is
`pillar-of-autum` + `display-1` + `cortex-alpha` + `terminal-zero`; `LINDA` is
retained as primary compute and last-stand virtualiser (on demand);
`remote-worker` is primary with pill as fallback. `terminal-nx-01` is retained
high priority; `remote-builder` is medium priority; the printer is in low-power
standby. Monitoring moves to `pillar-of-autum`; `local-nas` becomes a
powered-down **full-retention system archive** after verification. Gitea moves
to `remote-worker`, LDAP stays on `cortex-alpha`, Nextcloud is retired, and
`zeroclaw` is retired. All WireGuard keys/peers remain valid. `alpha-one` is
offline; `alpha-three`, `gaming-host-1`, and `alpha-one` are release/mothball
candidates. Machine configs, topology, and goldens stay in-tree as the frozen
rebuild blueprint — they are not deleted during decommissioning.
**Unmanaged fleet member:** `cluster-box` — external passthrough from the
`Malayalam` flake (owned and operated by dlyon on GitLab; John88 holds
architectural authority only). Not covered by topology transforms, golden tests,
or CI build jobs. Deployment metadata only may be overridden (nixinate
`extendModules` + `mkForce`). See `flake.nix` cluster-box block and the
Malayalam repo's `documents/architecture-passthrough.md`.
Nginx vhosts managed fleetwide: ~25 named vhosts — topology-driven on
cortex-alpha (11 named + catchall, incl. `print-controller.johnbargman.net`),
ad-hoc on remote-worker (10), alpha-three (2: agentic-gateway, ollama),
gaming-host-1 (1). Game servers on gaming-host-1 are disabled (2026-10-04).

### Active Architecture (Production)

The production architecture uses JSON topology files as the single source of truth,
processed through the `mktopology` pure function at the flake level:

**Data Flow:**
```
topology/<machine>.json (per-machine topology data — single source of truth)
↓
mayo:lib/ketchup/mktopology.nix (flake-level pure function: JSON → config attrset)
↓
topologyConfigs (attrset of hostname → config attrset, merged into modules list)
```

**Active Files:**

> **Shared library layers (mayo-split Step 3b, 2026-11-11).** The library lives
> in the `mayo` flake input (`github.com/Bargman-Tech/mayo`, locked in
> `flake.lock`), split into two layers per the demarkation ruling — **Ketchup**
> (`lib/ketchup/`, topology + host management) and **Mayo** (`lib/mayo/`,
> system configuration helpers + other library assets, incl. golden tooling).
> Consumers import the **layer APIs** (`mayo:lib/ketchup/topology_library.nix`,
> `mayo:lib/mayo/mayo_library.nix`) — flake-level as `"${mayo.lib}/…"`, modules
> as `"${self.inputs.mayo.lib}/…"` — and supply the repo-relative seams
> (`topologyDir`, `pubKeyDir`, `repoRoot`). Secret-Sauce (machine configs,
> secrets, real topology data) stays parent-side. The layers never import each
> other, so the eventual Ketchup/Mayo repo separation is a directory move
> (deferred per user ruling). Entries below prefixed `mayo:` are in that input.
> **Never re-vendor the engine** — LDR-001 D-10.

- `topology/<machine>.json` — Per-machine topology data (coordinates, planes, DNS, nginx, firewall, WireGuard)
- `goldens/<machine>.json` — Golden test references (sacrosanct)
- `mayo:lib/ketchup/topology_library.nix` — **Ketchup API**: `ketchup.mktopology` (seams pre-bound, overrideable), `ketchup.registry`, `ketchup.generators.*` (nine), `ketchup.mkHostsEntries`, `ketchup.mkKnownHosts`, `ketchup.deriveTopo`/`coordToIp`, `ketchup.validate`
- `mayo:lib/ketchup/mktopology.nix` — Topology-to-config orchestrator (F-33 tolerant `resolveBackupPaths`)
- `mayo:lib/ketchup/mkRegistry.nix` — Cross-machine topology registry (10 validators; `topologyDir` + `repoRoot` injected)
- `mayo:lib/ketchup/mkHostsEntries.nix`, `mayo:lib/ketchup/mkKnownHosts.nix` — Host management (`/etc/hosts` entries, known-hosts construction)
- `mayo:lib/ketchup/gen*.nix` — Nine pure generators: firewall, dns, nginx, backup, wireguard, network, forwarding, tailscale, monitoring
- `mayo:lib/ketchup/{validate,utils}.nix` — Topology validation helpers
- `mayo:lib/mayo/mayo_library.nix` — **Mayo API**: `mayoLib.rcloneTarget`, `mayoLib.golden.*` (serializeConfig, coverage, apps, compareConfigs)
- `mayo:lib/mayo/rclone-target.nix` — rclone-target options module (the options `genBackup` writes into)
- `mayo:lib/mayo/golden/` — Golden tooling (library surface — ruling 2026-11-11): `serialize-config.nix`, `coverage.nix` (data-injected audit), `apps.nix` (`mkDumpConfigApp`/`mkValidateGoldensApp`), `compare-configs.sh`
- `mayo:lib/mayo/monitoring/` — Grafana dashboard tooling (secret-sauce plan R2, 2026-11-12): `genDashboard.nix` (inventory → dashboard attrsets; `datasource` injected) + `dashboard_templates/` (all 9 dashboards generated — no static dashboard JSON). Fleet data (workstation split, label overrides) arrives via the parent's inventory.
- `nix-github-ci` — GitHub Actions CI engine (secret-sauce plan R1, 2026-11-12; `github.com/Bargman-Tech/nix-github-ci`, public): `lib.mkCi` (workflow assembly; `fleet = { exclusions, profileTarget, x86TimeoutMinutes, ipScanExcludes }` injected) + `lib.ciLibrary` + the `generate/validate-ci-workflow` apps. Consumed gitlab-ci-style; `goldens/ci.json` + `check-ci` stay parent-side.
- `lib/monitoring/inventory.nix` — Monitoring inventory (union of blessed scrape baseline + config-derived discovery; feeds dashboards; carries the fleet presentation data injected into mayo templates)
- `documentation/monitoring-automation.md` — Dashboard/inventory automation (Phase 1 done; Phase 2 scrape generation is future work)
- `documentation/topology-principle.md` — Canonical architecture principle
- `modules/enable-wg-topology.nix` — WireGuard client module (deployed on 16 machines; pending migration to genWireguard in overlord-iii)
- `topologyConfigs` — Attrset merged into each `nixosConfiguration` via `modules` list (flake.nix)

### Two-Layer Topology Architecture (Active)

The mktopology architecture implements the pure JSON-to-config generator pattern
at the flake level, eliminating the need for a NixOS module for topology. The
architecture uses pure generators (gen*.nix) called by the `mktopology` function:

**Architecture Pattern:**
```
topology/<machine>.json (single source of truth — JSON data)
↓
gen*.nix generators (pure functions: JSON → config attrset)
↓
mktopology.nix (orchestrator: merges generator outputs per machine)
↓
topologyConfigs (attrset of hostname → config attrset)
↓
flake.nix (merges into each nixosConfiguration's modules list)
│
NixOS module merge (user machine config + topology config)
↓
final configuration
```

**Key Principles:**
- Generators are pure JSON-to-attrset functions — no module system, no user Nix
- mktopology is a pure function: `path → { hostname = config attrset; ... }`
- WireGuard hub config is generated (conditional on `topology.wireguard`); clients remain on `enable-wg-topology.nix` until overlord-iii
- `specialArgs = { inherit topologyData; }` still passes raw JSON to machines for backward compat

**Generator Files:** (mayo-split Step 3b: all live in the `mayo` input's
Ketchup layer — `mayo:lib/ketchup/…` — see the Active Files note)
- `mayo:lib/ketchup/genFirewall.nix` — Firewall generator (conditional)
- `mayo:lib/ketchup/genDns.nix` — DNS/DHCP generator (conditional)
- `mayo:lib/ketchup/genNginx.nix` — Nginx proxy generator (always active)
- `mayo:lib/ketchup/genBackup.nix` — Backup generator (conditional)
- `mayo:lib/ketchup/genWireguard.nix` — WireGuard generator (hub-only; client migration deferred to overlord-iii)

**Status:** `mktopology` is live for all machines with topology JSON files.
`enable-wg-topology.nix` remains deployed for WireGuard clients (pending migration in overlord-iii).
`topology-derive.nix` was archived, then **removed** in the mayo-split Step-3
dead-code prune (2026-11-11), together with the retired `core-router*.nix`
modules — all pre-dead (never imported; already referenced files that never
existed).

### Topology-Gen Branch (Merged)

The `planar-topology` / `overlord-ii-planar-topology` branches overhauled the topology system:
- JSON topology files (`topology/<machine>.json`) replacing `.nix` per-machine data
- `lib/topology/mktopology.nix` — flake-level pure function replaces topology-derive.nix module *(since moved: `mayo:lib/ketchup/mktopology.nix`)*
- `lib/topology/gen*.nix` — pure generators (firewall, DNS, nginx, backup, wireguard) *(since moved: `mayo:lib/ketchup/`)*
- Generators wired via `topologyConfigs` in flake.nix, not via commonModules
- `topology-derive.nix` archived to `lib/topology/archive/` *(archive removed 2026-11-11)*
- WireGuard hub integration live; client migration deferred to overlord-iii
- Goldens regenerated for all machines
- `genNginx.nix` ACME propagation bug fixed
- Extensive test coverage added

---

## CRITICAL Constraints

### Flake Update Policy (User Ruling 2026-10-05)
`nix flake update` is allowed **per input only** (e.g. `nix flake update nixpkgs_stable`).
Wholesale `nix flake update` (all inputs at once) is **PROHIBITED** — input drift
must be deliberate and reviewable, one input at a time.

### Formatter Configuration
**DO NOT CHANGE THE FORMATTER CONFIGURATION** without explicit user approval.
- Current formatter: `nixpkgs.nixpkgs-fmt` (declared in `formatter."x86_64-linux"`)
- Formatting enforced via `checks.x86_64-linux.formatting` (`nixpkgs-fmt --check`)
- Dead code enforced via `checks.x86_64-linux.deadnix` (`deadnix --no-lambda-pattern-names`)
- Both run via `nix flake check` and in CI
- Do NOT run `nix fmt` on the entire codebase without explicit permission.

### Git Worktree Workflow

**Always use worktrees for parallel development.**

```bash
# Check which worktree you're in:
git worktree list

# Create a new worktree:
git worktree add /tmp/nixos-<descriptive-name> -b <branch-name>

# Clean up when done:
git worktree remove /tmp/nixos-<descriptive-name>
```

**Rules:**
1. NEVER work on the same branch in two worktrees
2. Always check `git worktree list` before starting work
3. Use descriptive paths: `/tmp/nixos-<purpose>`
4. Use descriptive branch names: `fix/...`, `feat/...`, `refactor/...`
5. Clean up worktrees when done

### Golden Test (Simulation-Driven Development)

The golden test is our primary integrity mechanism.

**Philosophy:**
- Golden tests validate that configuration hasn't changed from prior state
- This is regression testing — completely separate from topology generation
- Topology generates config; goldens validate config. Related but unrelated.
- All failures are errors — no silent failure; deployment is blocked
- Intended changes require manual golden update
- Coverage grows over time — every new machine eventually gets a golden

```bash
nix run .#validate-goldens -- cortex-alpha
```
**DO NOT DEPLOY** if golden test fails.

### Golden Tests Must NEVER Be Changed by Restructuring

**Rules:**
- Golden regeneration is ONLY for intentional configuration changes
- Code restructuring must NEVER require golden regeneration
- If `validate-goldens` fails after refactoring, the refactoring introduced a side effect
- The user explicitly authorizes all golden updates

### Structure Checks (Enforced Boundaries, LDR-001 D-11)

The architecture boundaries are enforced as `nix flake checks`, not just
documented. Lint scripts live in `mayo:lib/mayo/lints/` (reach them via
`mayoLib.lints.*`); the consuming repos wire them as checks:

- `structure-layer-boundary` — Ketchup ↔ Mayo never import each other
- `structure-api-freeze` — consumers touch only `topology_library.nix` /
  `mayo_library.nix` (bare `${mayo.lib}` directory refs are fine)
- `structure-anti-vendor` — mayo-owned files never reappear under `lib/`
- `structure-d08` (machine repos) — no ciphertext, no `age -d`, `secrets/`
  fileless, no repo-root escapes
- `split-ready` / `known-hosts-identity` / `schema-contract` — eval-time
  asserts (layer APIs resolve from seams alone; every wired machine carries
  the full canonical `mkKnownHosts` set; the `bargman-tech` export keeps its
  shape)

**Execution rule:** `nix flake check` only *builds* its checks — executable
checks must be `runCommand`-wrapped (`mkLintCheck` in both flakes) or the
lint never runs. Violating any of these checks is a build failure. Details:
`opencode/plans/structure-checks-PLAN.md`.

### WireGuard Public Keys
Public keys are read from `secrets/public_keys/wireguard/wg_${name}_pub` files
using `builtins.readFile`. The transformation function requires `self` (the flake)
to construct paths. **DO NOT use placeholder keys.**

### Secrex Private Key
WireGuard private key is managed by secrix:
```nix
secrix.services.wireguard-wireg0.secrets.cortex-alpha.encrypted.file =
  ../../secrets/private_keys/wireguard/wg_cortex-alpha;

networking.wireguard.interfaces.wireg0.privateKeyFile =
  config.secrix.services.wireguard-wireg0.secrets.cortex-alpha.decrypted.path;
```

### Nix Script Standards
- **NEVER** use `pkgs.writeShellScript` or `pkgs.writeShellScriptBin`.
  ALWAYS use `pkgs.writeShellApplication` with explicit `runtimeInputs`.
- **NEVER** use bare command names or `${pkgs.foo}/bin/foo`.
  ALWAYS use `lib.getExe` or `lib.getExe'`.
- See prime directives #18 and #19 for examples.

---

## Common Tasks

### Validate Against Golden Test
```bash
nix run .#validate-goldens -- cortex-alpha
```
**Golden tests are sacrosanct** — if this fails, the code is wrong.

### Validate All Machines
```bash
for m in $(ls machines/); do
  nix run .#validate-goldens -- "$m" 2>&1 | tail -1
done
```

### Generate New Golden File (Config Changes Only)
```bash
nix run .#dump-config -- cortex-alpha | jq -S . > goldens/cortex-alpha.json
```
**Only for intentional configuration changes.** Never during restructuring.

### Add a New Machine to Topology
1. Create `topology/<machine-name>.json` (use `_template.json` as reference)
2. Create the machine's config in `flake.nix` (use `mkX86_64` or `mkAarch64`)
3. Register in `flake.nix` with `mkX86_64` or `mkAarch64` — topology config is automatically merged via `topologyConfigs`
4. Generate golden: `nix run .#dump-config -- <machine-name> | jq -S . > goldens/<machine-name>.json`
5. Validate: `nix run .#validate-goldens -- <machine-name>`

### Dump Full Configuration
```bash
nix run .#dump-config -- cortex-alpha > config.json
```

### Compare Between Revisions
```bash
./scripts/compare-configs.sh cortex-alpha main HEAD
```

### Long-Running Build Monitoring
Use tmux + log files for any build > 30 seconds:
```bash
tmux new-session -d -s build-<machine> \
  "nix build .#nixosConfigurations.<machine>.config.system.build.toplevel \
  --no-link --print-out-paths 2>&1 | tee /tmp/build-<machine>.log; \
  echo BUILD_DONE | tee -a /tmp/build-<machine>.log"

# Monitor:
tail -5 /tmp/build-<machine>.log        # progress
grep -i "error:" /tmp/build-<machine>.log  # errors
grep BUILD_DONE /tmp/build-*.log        # completion
```

### QEMU Bargman Greeter Test Harness
```bash
nix run .#bargman-greeter-vm           # visual verification
nix run .#bargman-greeter-vm-serial    # headless serial debug
nix build .#checks.x86_64-linux.bargman-greeter-login-test -L  # golden screenshot
```

### Query Available Ollama Models

Before adding models to `services/ollama.nix` or LiteLLM backends, verify the
model exists in the Ollama registry and check its available sizes/context windows.

**Fetch the full model list:**
```bash
# Complete list of model families and tags (~250 families, ~540 tags)
curl -s https://ollama.com/library | grep -oP 'href="/library/[^"]+' | sed 's|href="/library/||' | sort -u
```

**Check a specific model's available tags and context:**
```bash
# Example: qwen3.6
curl -s https://ollama.com/library/qwen3.6 | grep -E "([0-9]+b|context|latest)" | head -20
```

**Use the API to verify a model exists before pulling:**
```bash
# Check if a model tag exists (returns 200 or 404)
curl -s -o /dev/null -w "%{http_code}" https://ollama.com/library/qwen3.6:27b
```

**Query a live Ollama instance for loaded models:**
```bash
# List models on LINDA's Ollama (requires SSH or WireGuard access)
curl -s http://10.88.127.88:11434/api/tags | jq '.models[].name'

# Show model details (context length, quantization, parameters)
curl -s http://10.88.127.88:11434/api/show -d '{"name":"qwen3.6:27b"}' | jq '.model_info | to_entries[] | select(.key | test("context|parameter|quantiz"))'
```

**Key model families (as of 2026-09):**

| Family | Sizes | Context | Notes |
|--------|-------|---------|-------|
| qwen3.6 | 27b, 35b | 256K | Vision, tools, thinking |
| qwen3.5 | 0.8b–122b | 128K–256K | Multimodal |
| qwen3 | 0.6b–235b | 32K–128K | Dense + MoE |
| qwen2.5 | 0.5b–72b | 128K | Stable, well-tested |
| gemma4 | e2b–31b | 128K–256K | MoE 26b (3.8B active) |
| gemma3 | 270m–27b | 128K | Vision |
| deepseek-r1 | 1.5b–671b | 128K | Reasoning |
| llama3.1 | 8b–405b | 128K | Meta |
| llama4 | — | — | Latest Meta |
| mistral | 7b+ | 32K–128K | Various |
| phi4 | 14b | 16K | Microsoft |

**Workflow for adding a new model:**
1. Check `https://ollama.com/library/<family>` for available tags
2. Verify the tag exists and note its size/context
3. Confirm the model fits the target machine's RAM (model + KV cache)
4. Add to `loadModels` in `services/ollama.nix`
5. Create a Modelfile with appropriate `num_ctx` and `num_thread`
6. Register in `machines/alpha-three/default.nix` LiteLLM backends
7. Regenerate golden for affected machines

---

## Pending Decisions

### Cluster-box MAX_QUEUE Configuration
**Date:** 2026-09-19
**Status:** Deferred — needs fleet-wide queue policy decision

**Context:**
- Cluster-box runs `laguna-xs-2.1:q4_K_M` (33.4B params) with NUM_PARALLEL=1 (default)
- Processing time: ~30 min per request (24K tokens at62 tok/s)
- Current MAX_QUEUE=512 (Ollama default) — allows up to512 requests to wait
- LiteLLM per-model timeout=3600s (1 hour), request_timeout=28800s (8 hours)
- With MAX_QUEUE=512, last request waits ~256 hours — long after all timeouts expire

**Trade-off:**
- Low MAX_QUEUE (4-8): Fast failure notification, no silent timeouts, but rejects batch jobs
- High MAX_QUEUE (64-512): Buffers burst traffic, but requests queue for hours then timeout silently
- Middle ground (16-32): ~8-16 hours buffer, still no queue depth visibility

**Recommendation:** MAX_QUEUE=8 — matches timeout reality, fast failure is more valuable than silent queuing, NUM_PARALLEL=1 is the real bottleneck

**Action required:** Set MAX_QUEUE on cluster-box and LINDA when queue policy is decided. Also consider NUM_PARALLEL increase if batch throughput is needed.

---

## Deployment Flow

> **SUSPENDED (2026-11-28, D-13).** Do not deploy during the fold-down. The
> flow below applies only to a future re-raise, on a user-authorised branch.

1. Run golden test: `nix run .#validate-goldens -- <machine>`
2. Verify WireGuard keys exist: `ls secrets/public_keys/wireguard/wg_*_pub`
3. Check for warnings in nix eval output
4. Deploy with appropriate caution


