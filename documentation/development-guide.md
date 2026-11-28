# Development Guide

Consolidated reference for codebase structure, coding conventions, and development practices.

---

## Repository Structure

### Root Level
- `flake.nix` - Main flake definition with inputs, outputs, and system configurations
- `AGENTS.md` - Instructions for AI agents working on this repository

### Core Configuration Directories
- `machines/` - Machine-specific NixOS configurations
  - One subdirectory per host (e.g., `cortex-alpha/`, `terminal-zero/`)
  - Each contains `default.nix` for primary config and `hardware-configuration.nix` for auto-generated hardware details
- `topology/` - Planar topology data (JSON, single source of truth)
  - `<machine>.json` - Per-machine topology (coordinate, planes, hub relationships, DNS, nginx, firewall, WireGuard)
  - `_template.json` - Template for new machines
- `goldens/` - Golden test files (sacrosanct)
  - `<machine>.json` - Golden test references for each machine (x86-bootstrap has none)
  - `ci.json`, `bargman-greeter-vm.json` - Non-machine golden references
- `lib/monitoring/` - Monitoring inventory (reads `self`; fleet data source for dashboards — deliberately **not** in the pure topology toolset)
  - `inventory.nix` - scrape inventory (baseline ∪ config-derived discovery) + fleet presentation data (workstation split, label overrides) injected into mayo's templates
- `lib/` holds no other library code — the shared engines live in flake inputs:
  - `mayo:lib/ketchup/` (mktopology, mkRegistry,
    mkHostsEntries, mkKnownHosts, all `gen*`, validate, utils + the
    `topology_library.nix` API) and `mayo:lib/mayo/` (rclone-target +
    `mayo_library.nix` API + `golden/` tooling: serialize-config, coverage,
    dump-config/validate-goldens app builders, compare-configs)
  - Consumers import the layer APIs (`ketchup/topology_library.nix`,
    `mayo/mayo_library.nix`) and supply `topologyDir`/`pubKeyDir`
  - `nix-github-ci:lib/` — GitHub Actions CI engine (`mkCi` + `ciLibrary`;
    fleet data injected, secret-sauce plan R1)
- `modules/` - NixOS modules
  - `enable-wg-topology.nix` - WireGuard client module (deployed on 16 machines)
  - Also `lightdm-webkit2-greeter.nix`, `nixos-deployment-exporter.nix`, `smart-monitoring.nix`, `ssh-multiplex.nix`, `sysdiag.nix`, `vllm.nix`
  - Removed as dead code (2026-11-11 mayo-split prune): `core-router.nix`,
    `core-router-topology.nix`, and the archived `topology-derive.nix` — never
    imported, and already referencing files that never existed
- `environments/` - Environment modules for software collections (e.g., `code.nix`, `browsers.nix`)
- `users/` - User account configurations (one file per user)

### Supporting Directories
- `lib/` - Shared utility functions and libraries
- `services/` - Service-specific configurations (e.g., `prometheus.nix`, `ollama.nix`, `nix-cache-serve.nix`)
- `server_services/` - Server-specific service configurations (e.g., `gitea.nix`, `postgres.nix`, `git-ssh.nix`, `nextcloud.nix`; `game_servers/` is disabled)
- `modifier_imports/` - System-wide modifiers and features (virtualization, builders, energy saving)
- `secrets/` - Encrypted secrets managed by secrix
  - `private_keys/` - WireGuard private keys (encrypted)
  - `public_keys/` - Public cryptographic keys (`wireguard/`, `host_keys/`)
- `scripts/` - Utility scripts
- `tests/` - NixOS tests and validation
- `snippets/` - Reusable configuration snippets

### Web and Assets
- `webroot/` - Static web content
- `pkgs/` - Custom package derivations

---

## Code Conventions

### Architecture Overview

The repository uses a **topology-driven architecture** for network configuration. Planar JSON topology data lives in `topology/<machine>.json`, transformation functions in the mayo Ketchup layer (`mayo:lib/ketchup/`) convert topology data to NixOS config, and golden tests in `goldens/` validate output.

### Module Organization
- **Flake-based**: All configurations use Nix flakes for reproducibility
- **Modular imports**: Configurations import from `environments/`, `services/`, and `lib/`
- **Machine-specific**: Each machine in `machines/` has its own config importing shared modules
- **Topology-driven**: Network config derived from `topology/*.json` via the mayo Ketchup layer (`mayo:lib/ketchup/`) transformers

### File Patterns
- **Options first**: Each module starts with `options` block defining configurable settings
- **Config second**: Followed by `config` block implementing the logic
- **Relative imports**: Use paths like `../../modules/enable-wg-topology.nix` for local modules

### Key Conventions
- **CamelCase variables**: For attribute names (e.g., `enableService`)
- **Kebab-case files**: Filenames use hyphens (e.g., `nextcloud.nix`)
- **Conditional logic**: Use `lib.mkIf` for optional configurations
- **Default values**: Apply with `lib.mkDefault` for overridable settings
- **Executable paths**: Always use `lib.getExe` for tool invocations (never bare command names)

### Common Patterns
- **Package lists**: Group with `with pkgs; [ package1 package2 ]`
- **Service enabling**: `services.myService.enable = true;`
- **Attribute sets**: Format as multi-line for readability
- **String interpolation**: Use `${variable}` for dynamic strings

### Import Hierarchy
- Machines import environments for software stacks
- Environments may import services for specific features
- Libraries provide utilities used across modules
- Modifiers add global system features

### ⚠️ Prohibited Practices

These practices are strictly prohibited in this repository:

- **Docker** — Antithetical to Nix purity
- **Cloud provider dependencies** — Self-hosted infrastructure only
- **Imperative configurations** — Everything must be declarative
- **Unpinned flake inputs** — All inputs must be pinned
- **Committing unencrypted secrets** — Use secrix for all secrets
- **Direct nixpkgs_unstable input access** — Use the `unstable` arg passed through `_module.args`
- **`pkgs.writeShellScript` / `pkgs.writeShellScriptBin`** — Always use `pkgs.writeShellApplication` with explicit `runtimeInputs`
- **Bare command names** (`tar`, `find`, `sleep`) — Always use `lib.getExe` or `lib.getExe'`

---

## Development Workflow

### Pre-Commit Checklist

- [ ] Run `nix fmt` to format code (do NOT run on entire codebase without explicit permission)
- [ ] Run `nix flake check` to validate
- [ ] Run `nix flake show` to verify evaluation
- [ ] Run `nix run .#validate-goldens --option builders '' -- <machine>` to verify config against golden
- [ ] Test build with `nixos-rebuild build --flake .#hostname`
- [ ] Write descriptive commit message
- [ ] Verify no secrets are committed

### Adding a New Machine

1. Create topology file: `topology/<machine>.json` (use `_template.json` as reference)
2. Register in `flake.nix` with `mkX86_64` or `mkAarch64`
3. Generate WireGuard keys and encrypt with secrix:
   ```bash
   wg genkey | tee /tmp/priv | wg pubkey > /tmp/pub
   cat /tmp/priv | nix run .#secrix encrypt secrets/private_keys/wireguard/wg_<machine> -- -u John88 -s <machine>
   cp /tmp/pub secrets/public_keys/wireguard/wg_<machine>_pub
   rm /tmp/priv /tmp/pub
   ```
4. Generate golden: `nix run .#dump-config --option builders '' -- <machine> | jq -S . > goldens/<machine>.json`
5. Validate: `nix run .#validate-goldens --option builders '' -- <machine>`
6. First deploy via LAN IP, then switch to WireGuard

### Fold-Down / Frozen-Branch Protocol (2026-11-28, LDR-001 D-13)

`jb/phase-C` @ `a555af0` is the **frozen last-known-good**. Documentation was
merged to `main`; decommissioning proceeds on `folddown/decommission`.

- **Do not** deploy, run `nix flake update`, or regenerate goldens on the frozen
  revision.
- **Do not** delete machine directories, topology files, or goldens — the frozen
  revision must still evaluate and pass its structure checks.
- The frozen revision is the rebuild blueprint; a re-raise starts from it on a
  new branch, with `topology/*` edited for the new WAN/DDNS/WireGuard endpoint.
- Decommissioning changes that alter evaluation are intentional and carry
  user-authorised goldens.
- Doctrine and gates: [`folddown-and-transit.md`](./folddown-and-transit.md).

### Deployment

```bash
# Deploy a machine (nixinate)
nix run .#hostname --option builders '' -- switch

# Check config against golden
nix run .#validate-goldens --option builders '' -- hostname

# Dump machine config
nix run .#dump-config --option builders '' -- hostname | jq -S .

# Dry-run activation
nix run .#hostname --option builders '' -- --dry-activate
```

---

## ARM Deployment

ARM deployments use a two-stage process: a generic bootstrap image, then the device-specific configuration deployed over SSH.

### Bootstrap Image

The bootstrap image (`.#packages.aarch64-linux.arm-bootstrap`) is a generic, reusable image for ALL ARM devices.

**What it provides:**
- Open SSH on port 22 (all interfaces)
- Users: John88, deploy, inspect
- Avahi/mDNS discovery (`nixos-bootstrap.local`)
- No WireGuard — that's part of the actual config
- Cross-compiled from x86_64, minimal closure
- `nix.settings.trusted-users = [ "deploy" ]` — required for nixos-rebuild

**Build and flash:**
```bash
nix build .#packages.aarch64-linux.arm-bootstrap --no-link --print-out-paths
dd if=<path>/sd-image/nixos-*-aarch64-linux.img of=/dev/sdX bs=4M status=progress conv=fsync
```

### Device Discovery
```bash
avahi-resolve -n nixos-bootstrap.local
# Or check DHCP leases on your router
ssh -p 22 deploy@<device-ip>
```

### Host Key Extraction
```bash
# Extract public key
ssh -p 22 deploy@<device-ip> "sudo cat /etc/ssh/ssh_host_ed25519_key.pub"
# Store in secrets/public_keys/host_keys/<hostname>.pub

# Extract private key for secrix backup (NOT runtime decryption)
ssh -p 22 deploy@<device-ip> "sudo cat /etc/ssh/ssh_host_ed25519_key" > /tmp/arm-host-key
cat /tmp/arm-host-key | nix run .#secrix encrypt secrets/host_keys/<hostname>_ssh_host_ed25519 -- -u John88
# The SSH host private key is the root of trust for secrix — encrypted copy is for operator backup only
```

### Deploy Over SSH

```bash
# Temporarily point flake.nix at LAN IP, then deploy:
NIX_SSHOPTS="-p 22" nixos-rebuild switch --flake .#<hostname> --target-host deploy@<device-ip> --sudo

# Reset flake.nix to WireGuard IP when done
```

### Determinate Nix and Cross-Compilation

- **Bootstrap image must NOT include Determinate Nix** — `determinate-nixd` cannot be cross-compiled
- ARM machines use `dt = true` (Determinate Nix) — built natively on first deployment
- Local x86_64 host and all remote builders MUST run Determinate Nix to avoid protocol mismatch

---

## Troubleshooting

### Nix-Specific
- Check syntax: `nix flake check`
- Review build logs: `nix log <derivation>`
- Debug expressions: `nix repl`

### Deployment, Secret, and Network Issues
See `documentation/operations-runbooks.md` for common commands covering SSH connectivity, VPN verification, secrix troubleshooting, WireGuard status checks, and firewall debugging.

---

## Reference

- **Formatter**: `nixpkgs.nixpkgs-fmt` (enforced via `nix flake check`)
- **Dead code**: `deadnix` (enforced via `nix flake check`)
- **Golden tests**: `goldens/<machine>.json` — canonical validation references
- **Topology**: `topology/<machine>.json` — single source of truth for network configuration
- **Formatter constraints**: Do NOT run `nix fmt` on entire codebase without explicit permission
