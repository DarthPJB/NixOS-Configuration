# Operations Runbooks

Consolidated reference for operational procedures, security model, and secret management.

---

## Maintenance Schedule

### Daily
- Check system logs for errors
- Verify service status
- Monitor disk usage
- Check backup status
- Review security alerts

### Weekly
- Run Nix garbage collection
- Update flake inputs
- Review system performance
- Test disaster recovery

### Monthly
- Security audit
- Performance optimization
- Backup verification
- System updates
- Capacity planning

### Quarterly
- Full system backup
- Hardware inspection
- Security review
- Disaster recovery test

---

## Fold-Down Runbook (2026-11-28, LDR-001 D-13/D-14/D-15)

> **ACTIVE.** Minimal scenario: **`pillar-of-autum` + `display-1` +
> `cortex-alpha` + `terminal-zero`**. `LINDA` is the primary compute host and
> last-stand virtualiser (on demand); `pillar-of-autum` // `remote-worker` are
> the live pair, and `local-nas` becomes the data/telemetry black box. Full
> doctrine and open decisions:
> [`documentation/folddown-and-transit.md`](./folddown-and-transit.md).
> Frozen reference: `jb/phase-C` @ `a555af0`; work runs on
> `folddown/decommission`. **No deploys or golden regeneration on the frozen
> revision.** Code-level commit sequence:
> `opencode/plans/folddown-decommission-PLAN.md` § “Code change sequence —
> next commits”.

### Minimal-scenario set

| System | Role in the minimum | Low-power posture |
|---|---|---|
| `cortex-alpha` | LAN router/NAT/firewall, DHCP/DNS, WireGuard hub | Mobile-data WAN fallback; local DNS cache; low TTL |
| `pillar-of-autum` | Local web gateway, TLS/ACME, LiteLLM **control** `:4000`, Open-WebUI `:8081`, **Prometheus `:8080`/Grafana `:3101`** | No local inference; reduced scrape set |
| `display-1` | Minimal display/kiosk/console | Lowest-power display path |
| `terminal-zero` | Operator fallback computing/console | On-demand; local console before WAN |
| `terminal-nx-01` | High-priority retained workstation | On-demand |
| `LINDA` | Inference/heavy compute, last-stand virtualiser, VM/data estate | **On demand** — no autostart model loads or heavy VMs |
| `remote-worker` | Primary offsite web/ACME pair; client sites; forge optional | Maintained; client scope untouched |
| `print-controller` | Klipper printing | Low-power standby; currently offline |
| `remote-builder` | CI/cache | Medium priority; retained |
| `local-nas` | **System archival black box** | **Powered down and dormant (D-20)**; Gitea/Nextcloud data expendable (D-19); never wipe |

### Remaining active systems by location

Active = still in `nixosConfigurations`; live status observed 2026-11-29.

**Onsite:** `cortex-alpha` (online), `pillar-of-autum` (online), `LINDA`
(online/on demand), `display-1` (online; display-console only; frozen final
image), `terminal-nx-01` (online), `display-2` (offline), `terminal-zero`
(online, current generation, degraded by rclone obsidian lock;
network/WG/DNS/web pass), `print-controller` (offline/standby), `arm-builder`
(offline; final display-1 build wave, then cold-retain).

**Offsite:** `remote-worker` (online), `remote-builder` (online),
`cluster-box` (offline; external/unmanaged).

**Dormant/powered down:** `local-nas` (off), `alpha-one` (off), `alpha-three`
(off), `gaming-host-1` (retired; powered off), `alpha-two`, `storage-array`,
`display-0` (off).

`beta-one`, `arm-bootstrap`, `x86-bootstrap`, and `bargman-greeter-vm` are
build/test configurations, not fleet runtime systems.

### Grafana authentication

Deployed 2026-11-29:

- Local break-glass admin: `admin`, password from
  `secrets/grafana-admin-password` via the Grafana file provider.
- LDAP login: declarative `/etc/grafana/ldap.toml` and `auth.ldap` config in
  `services/prometheus.nix`.
- LDAP users receive **Viewer**; local admin remains the administrative account.
- LDAP directory requires `uid` and `mail`; `DarthPJB` has
  `mail: darthpjb@gmail.com`.
- Access was confirmed through Grafana after deployment.

Check/operate:

```bash
ssh -p 1108 deploy@pillar-of-autum \
  'systemctl status grafana --no-pager; journalctl -u grafana -n 50 --no-pager'
```

`/etc/grafana/ldap.toml` is generated from the Nix configuration. Do not edit it
on the host.

### Current gate status

- **Gate 1:** monitoring and TSDB copy done; `terminal-zero` is on the current
  generation with network/WG/DNS/web validated, but degraded by a failed
  `rclone-sync-obsidian-v3` stale lock; console validation and O-1/O-9 remain.
  `display-1` final image is pending the arm-builder final build wave.
- **Gate 2:** LiteLLM/UI and alpha-three done; optional Gitea/Open-WebUI/
  Nextcloud cleanup remains.
- **Gate 3:** complete — local-nas powered down and dormant.
- **Gate 4:** pair test pending.
- **Gate 5:** `gaming-host-1` powered off and retired; DNS/backup confirmation
  pending. `display-1` is frozen as the final display image; release
  `arm-builder` to cold-restorable status after that image is validated.
- **Gate 6:** cleanup, token revocation, final seed manifest, and second offline
  copy pending.

### Display-1 final image (D-21)

`display-1` is display/console-only. Do **not** add it to
`nix.buildMachines`; use `nix-shell`/`nix-env` with public caches for package
additions.

The display stack is declarative in `machines/display-1/default.nix`:

- `display-1-stack.service` starts Grafana (`fleet-cpu-disk-light`) in the
  first LibreWolf window;
- it waits for the window, issues `i3-msg split v`, then runs
  `vlc /nix/store/6vwr7r6ia9l504j51psgapji79k3q0k3-video-mix` in the second
  window;
- VLC ignores the non-media `.sh` helper in that directory;
- terminal autostart is disabled to preserve the two-window layout;
- the TBD URL is not part of this two-window stack; it would require a third
  window or replacing the VLC window.

`videoPath` uses `builtins.appendContext` to retain the prefetched store-path
dependency without `builtins.storePath`, so pure evaluation works. Evaluate
without building:

```bash
nix eval --raw \
  '.#nixosConfigurations.display-1.config.system.build.toplevel.drvPath' \
  --option builders ''
```

While `arm-builder` is powered for its final build wave, build the display-1
SD image and toplevel on a host that has arm-builder registered:

```bash
nix build .#packages.aarch64-linux.display-1 --no-link --print-out-paths
nix build .#nixosConfigurations.display-1.config.system.build.toplevel \
  --no-link --print-out-paths
```

Archive the image path, toplevel closure, checksums, and the exact commit as the
**last working image**. Validate on display-1:

- boots and reaches the graphical console;
- exactly two windows, tiled vertically;
- the top window is LibreWolf/Grafana `fleet-cpu-disk-light`;
- the bottom window is VLC playing the prefetched `video-mix` directory;
- the terminal service is intentionally not autostarted;
- WireGuard, DNS, and LAN web access work;
- no failed units;
- `nix-shell -p hello --run hello` works from public caches.

After validation, release `arm-builder` from active duty and retain its config,
image/closure, and keys as a cold-restorable builder. Do not wipe it.

### Low-power / low-bandwidth rules

- Start `LINDA` for a job, then release it; do not leave Ollama or heavy VMs
  resident.
- Keep pillar’s Ollama manual and single-model; do not run local inference on
  the gateway.
- Cortex must boot and route with a mobile WAN (USB tether/4G-5G) and no
  external DNS dependency.
- Disable or slow rclone syncs, Prometheus scrapes, Grafana, CI runners, print,
  ARM builds, and model pulls during the minimal window.
- Prometheus runs on pillar at `:8080` (LiteLLM moves to `:4000`) with a
  retention/size cap and reduced scrape set; local-nas stays off.
- Respect the data cap (O-9); stage updates/archives deliberately; compress.
- Power profile, idle disk spin-down, unused radios/GPU off, display blanking.
- Local console on `display-1`/`terminal-zero` must work without LAN or WAN.

### WireGuard restoration invariant (D-18)

`cortex-alpha` is the restoration anchor. Keep all WireGuard keys and peer
authorisations valid for routing:

- Do **not** delete or rotate `secrets/public_keys/wireguard/*`,
  `secrets/private_keys/wireguard/*`, or peer entries in `topology/*.json`.
- Do **not** move `cortex-alpha` to dormant or remove its topology.
- Bring up cortex DNS and outbound networking first, then the hub.
- Verify the hub peer set before/after a release:
  `ssh -p 1108 deploy@cortex-alpha 'sudo wg show wireg0 peers | wc -l'`
  (currently **19**).
- Restoration test: bring up a retained peer, confirm handshake/allowed IPs,
  then leave the peer set intact.

### Gate order — do not reorder

1. **Gate 0 — Preserve and verify.** Tag/bundle the repo; verify key custody;
   export non-expendable Nextcloud/MinIO/B2 archives; verify backup integrity
   with `rclone check` and checksum manifests; pull `gaming-host-1` final
   backups; inventory the local-nas telemetry (Prometheus TSDB, Grafana DB).
   **Local-nas Gitea/Nextcloud data is expendable (D-19) and needs no export.**
   Stop uploads only after verification.
2. **Gate 1 — Minimal set and monitoring.** Prepare `cortex-alpha` (including
   mobile-data WAN), `pillar-of-autum` (gateway + LiteLLM control + Open-WebUI
   + **Prometheus/Grafana**), `display-1`, and `terminal-zero`. Stand up pillar
   Prometheus `:8080` with a reduced scrape set; then stop local-nas
   Prometheus, copy `/var/lib/prometheus2/data` (2.4 GiB) to pillar, restore
   ownership, start and verify historical queries (D-16). Verify monitoring
   works without local-nas.
3. **Gate 2 — Services and database consolidation.** Move inference/heavy
   processing to `LINDA`; move LiteLLM/Open-WebUI from `alpha-three` to
   `pillar-of-autum` (`:4000`/`:8081`); **keep LDAP on `cortex-alpha`**; retire
   Nextcloud; release `alpha-three` after cutover; retain LINDA’s VM estate.
   **Gitea migration is not required for the black box; local-nas Gitea data is
   expendable (D-19).**
4. **Gate 3 — local-nas black box — complete.** `local-nas` was powered down on
   2026-11-29 and moved to `dormantConfigurations` (D-20); retain **all**
   disks/arrays as the full-retention system archive. Never wipe or repurpose.
   Loss of local-nas Gitea/Nextcloud data is accepted under D-19.
5. **Gate 4 — Pair.** Maintain `remote-worker` as primary; if it fails, allow
   `pillar-of-autum` to subsume it as the general local nginx gateway (O-10).
6. **Gate 5 — Releases.** `gaming-host-1` after backup verification;
   `alpha-one` mothballed in-tree; `remote-builder` retained medium priority;
   `terminal-nx-01` retained high priority; printer in low-power standby.
7. **Gate 6 — Clean.** Remove stale DDNS records; revoke tokens; wipe disks
   before disposal; record the final seed manifest. **Verify the WireGuard
   peer set before and after every release** (D-18).

### Acceptance tests

- With only the four minimum systems powered: LAN DHCP/DNS, WireGuard, internal
  web UI, local console, and monitoring (pillar) all work.
- After the TSDB copy: pillar returns historical queries spanning the
  2026-11-12 → 2026-11-28 blocks.
- With `local-nas` powered off: Prometheus `:8080`/Grafana and LiteLLM
  `:4000` continue; missing local-nas targets are expected, not alerts.
- Gitea is reachable on `remote-worker`; LDAP authentication comes from
  `cortex-alpha`; Nextcloud is retired.
- After every release, `wg show wireg0` still lists the authorised peers
  (currently 19).
- With `LINDA` added: inference and the last-stand VM start on demand.
- With the WAN removed: cortex fails over to mobile data; internal services
  remain reachable; cert renewals defer cleanly.
- With the data cap applied: no unbounded sync/model pull; services respond
  within their timeouts.

**Do not:** cancel Backblaze B2 (paid up; offsite copy), delete machine
configs/topology/goldens from the frozen branch, run `nix flake update`, or
wipe/repurpose `local-nas` — it is the data/telemetry black box.
Maintenance schedule above is **suspended** for the duration of the fold-down.

---

## User Accounts

| User | UID | Groups | Sudo | SSH Port | Scope | Purpose |
|------|-----|--------|------|----------|-------|---------|
| John88 | 1108 | wheel, libvirtd, video, vboxusers, dialout, disk, networkManager, systemd-journal | Yes (password) | 1108 | All | Primary user |
| build | 1111 | — | No | 22 | WireGuard only | Remote Nix builds |
| deploy | 1110 | wheel | NOPASSWD ALL | 1108 | WireGuard only | nixinate deployment |
| inspect | 1112 | systemd-journal | No | 1108 | WireGuard only | Passive system inspection |

Service accounts are isolated per-service. No shared accounts. No root login.

Port map: port 22 on the WireGuard plane is the **git-ssh plane** (`server_services/git-ssh.nix`) — `Match LocalPort 22` → `AllowUsers git@10.88.127.0/24 gitea@10.88.127.0/24`. `git` is the published Gitea SSH identity (forced command re-execs as `gitea`); `build` shares the same port via `users/build.nix` (`Match LocalPort 22 User build Address 10.88.127.0/24`). Admin/human SSH is port 1108 only (`environments/sshd.nix`). MinIO listens on 2222 (`server_services/minio-insecure.nix`).

---

## SSH Access Model

| Operation | User | Authorization | Example |
|-----------|------|---------------|---------|
| Passive inspection | `inspect` | Automatic (key-based) | `ssh -p 1108 inspect@10.88.127.52 "systemctl status"` |
| Read logs | `inspect` | Automatic (key-based) | `ssh -p 1108 inspect@10.88.127.52 "journalctl -u nginx -n 50"` |
| Check metrics | `inspect` | Automatic (key-based) | `ssh -p 1108 inspect@10.88.127.52 "df -h && free -m"` |
| Deploy configuration | `deploy` | Manual (user authorizes) | `nix run .#gaming-host-1 -- switch` |
| Administrative commands | `deploy` | Manual (user authorizes) | `ssh -p 1108 deploy@10.88.127.52 "sudo systemctl restart nginx"` |
| Personal access | `John88` | Manual (key-based) | `ssh -p 1108 John88@10.88.127.52` |
| Clone/push repositories (port 22, git-ssh plane) | `git` (re-execs as `gitea`) | Automatic (key-based via Gitea `authorized_keys`, forced command) | `git clone ssh://git@10.88.127.3:22/org/repo.git` |

### inspect User — Passive System Inspection

The `inspect` user is the standard way to passively access systems for monitoring, debugging, and status checks:

- **No sudo** — cannot modify system state
- **No wheel** — no privilege escalation
- **WireGuard only** — accessible only via VPN (10.88.127.0/24)
- **Read-only access** — can read logs, check services, view metrics

```bash
# Check service status
ssh -p 1108 inspect@10.88.127.52 "systemctl status nginx.service"

# Read recent logs (game-server units are disabled since 2026-10-04)
ssh -p 1108 inspect@10.88.127.52 "journalctl -u nginx -n 100"

# Check disk usage
ssh -p 1108 inspect@10.88.127.52 "df -h && zpool status"

# Check network connectivity
ssh -p 1108 inspect@10.88.127.52 "ip addr show wireg0 && wg show"
```

**SSH config alias (recommended):**
```
Host gaming-inspect
  HostName 10.88.127.52
  User inspect
  Port 1108
  IdentityFile ~/.ssh/id_ed25519_inspect
  IdentitiesOnly yes
```

### deploy User — Administrative Access

The `deploy` user has `NOPASSWD` sudo and is used for nixinate deployments and administrative commands. Requires manual user authorization.

```bash
# Deploy configuration
nix run .#gaming-host-1 -- switch

# Administrative command (requires manual SSH)
ssh -p 1108 deploy@10.88.127.52 "sudo systemctl restart nginx"
```

### build User — Remote Builds

The `build` user is used exclusively for remote Nix builds via `ssh-ng` protocol:

- **No sudo** — cannot modify system state
- **Port 22 (git-ssh plane)** — `Match LocalPort 22 User build Address 10.88.127.0/24` (`users/build.nix`); shares port 22 with `git`/`gitea`
- **WireGuard only** — accessible only via VPN

---

## Secrix Fast-Encryption Workflow

Secrix is the secret management system for this NixOS fleet. It uses [age](https://age-encryption.org/) encryption with SSH ed25519 keys as recipients. Secrets are encrypted to all fleet hosts and users, then decrypted at runtime on the target machine.

### Quick Reference

```bash
# Encrypt a secret (stdin → file)
echo -n 'SECRET_VALUE' | nix run .#secrix encrypt secrets/output_file -- --all-users --all-systems

# Encrypt a secret (file → file)
cat /path/to/plaintext | nix run .#secrix encrypt secrets/output_file -- --all-users --all-systems

# Encrypt for specific user only
echo -n 'SECRET_VALUE' | nix run .#secrix encrypt secrets/output_file -- -u John88

# Encrypt for specific system only
echo -n 'SECRET_VALUE' | nix run .#secrix encrypt secrets/output_file -- -s cortex-alpha

# Re-encrypt with new recipients
nix run .#secrix rekey secrets/existing_file -- -i ~/.ssh/id_ed25519 --all-users --all-systems

# Edit an encrypted secret
nix run .#secrix edit secrets/existing_file -- -i ~/.ssh/id_ed25519
```

### Flags Reference

| Flag | Description |
|------|-------------|
| `--all-users` | Encrypt to all users defined in `secrix.defaultEncryptKeys` |
| `--all-systems` | Encrypt to all host public keys in `secrets/public_keys/host_keys/` |
| `-u USER` | Encrypt to a specific user's keys |
| `-s SYSTEM` | Encrypt to a specific system's host key |
| `-r RECIPIENT` | Encrypt to an ad-hoc public key |
| `-i IDENTITY` | Private key for decryption (rekey/edit only) |

### Known Secrets Inventory

| Secret | Purpose | Status |
|---|---|---|
| `secrets/rclone-config-file` | rclone remote config (MinIO) for local backup targets | active — consumed via `topology/*.json` `backup.configFile` |
| `secrets/rclone-b2-config-file` | rclone B2 offsite config | active — consumed by `topology/local-nas.json` B2 replication targets. **B2 is paid up and retained as the offsite copy during fold-down (D-13).** |
| `secrets/b2_master_sync_token` | Backblaze B2 master application key | **Held in reserve (intentional, user decision 2026-10-05)** — not referenced by config today; retained for future use (e.g. bucket lifecycle management, account-level tooling). Do NOT delete as "orphan". |
| `secrets/github_org_runner_token`, `secrets/github_runner_token*`, `secrets/gitlab-PAT-token` | CI runner registration | **Late termination (≥ 1 month, D-13)** — revoke after `remote-builder` retirement. |
| `secrets/general-xai-key`, `secrets/openrouter-*`, `secrets/litellm-openai-env`, `secrets/*-openCODE-token` | LLM/API credentials | **Review and revoke** during fold-down; not required by the live pair. |
| `secrets/cache-priv-key` | cache signing key (in-house cache; harmonia, ex-nix-serve) | active — `services/nix-cache-serve.nix` |
| `secrets/gandi_dns01_token` | Gandi DNS-01 ACME | active |
| `secrets/public_keys/wireguard/wg_*_pub` | WireGuard public keys | active |

### Usage in NixOS Modules

**System Secrets:**
```nix
{
  secrix.system.secrets.my-secret = {
    encrypted.file = ../secrets/my_secret_file;
  };

  some-service.passwordFile = config.secrix.system.secrets.my-secret.decrypted.path;
}
```

**Service Secrets:**
```nix
{
  secrix.services.my-service.secrets.my-secret.encrypted.file =
    ../secrets/my_secret_file;

  some-service.passwordFile =
    config.secrix.services.my-service.secrets.my-secret.decrypted.path;
}
```

### How It Works

1. **Encryption time** (developer workstation): `secrix` reads the flake's `secrix.defaultEncryptKeys` and host public keys, encrypts to all specified recipients using age, outputs an age-encrypted file.
2. **Build time** (NixOS evaluation): The encrypted file path is stored in the Nix store; the module system knows where the decrypted file will be at runtime.
3. **Runtime** (target machine): A systemd service (`secrix-system-secrets.service` or per-service) decrypts using the host's SSH private key. Decrypted files are placed in `/run/system-keys/` (system secrets) or service-specific runtime directories. Files are accessible only to the specified user/group.

### Example: GitHub Runner Token

```bash
# 1. Get token from GitHub UI
# 2. Encrypt it
echo -n 'ABYJMUQ4OYIVQXKA5T6QOR3KHMFW2' | nix run .#secrix encrypt secrets/github_org_runner_token -- --all-users --all-systems

# 3. Reference in Nix
{
  secrix.services.github-runner-entropy-is-origin.secrets.github_org_runner_token.encrypted.file =
    "${self}/secrets/github_org_runner_token";

  services.github-runners.entropy-is-origin.tokenFile =
    "${config.secrix.services.github-runner-entropy-is-origin.secrets.github_org_runner_token.decrypted.path}";
}
```

### Example: WireGuard Private Key

```bash
# 1. Generate key
wg genkey | tee priv | wg pubkey > pub

# 2. Encrypt private key (ALWAYS include -u John88)
cat priv | nix run .#secrix encrypt secrets/private_keys/wireguard/wg_new-host -- -u John88 -s new-host

# 3. Store public key
cp pub secrets/public_keys/wireguard/wg_new-host_pub

# 4. Clean up
rm priv pub
```

### Troubleshooting

```bash
# Check if secret exists
ls -la secrets/my_secret_file

# Verify decryption on target
ssh -p 1108 deploy@10.88.127.50 "sudo ls -la /run/system-keys/"

# Check secrix service status
ssh -p 1108 deploy@10.88.127.50 "sudo systemctl status secrix-system-secrets.service"

# View secrix service logs
ssh -p 1108 deploy@10.88.127.50 "sudo journalctl -u secrix* -n 50"
```

### ⚠️ CRITICAL: Always Encrypt with `--all-users`

Every secret MUST be encrypted with `--all-users` (or `-u John88` at minimum). Failure to do this means the operator cannot decrypt keys for management, backup, or re-keying.

**Correct:**
```bash
# Encrypt for both user AND host
echo -n 'SECRET' | nix run .#secrix encrypt secrets/output -- -u John88 -s hostname

# Or encrypt for all users and all systems
echo -n 'SECRET' | nix run .#secrix encrypt secrets/output -- --all-users --all-systems
```

**WRONG (operator locked out):**
```bash
# NEVER encrypt for host only — operator cannot decrypt
echo -n 'SECRET' | nix run .#secrix encrypt secrets/output -- -s hostname
```

This applies to ALL secrets: WireGuard private keys, SSH host private keys, API tokens, and any other encrypted asset.

### Security Notes

- Secrets are encrypted to **all fleet hosts** by default (`--all-systems`)
- Each host can only decrypt using its own SSH private key
- Decrypted secrets exist only in tmpfs (`/run/`) and are lost on reboot
- Never commit plaintext secrets to the repository

---

## Security Layers

The infrastructure implements a 5-layer security model:

1. **Physical** — Secure hardware locations, physical access controls, environmental controls
2. **Network** — WireGuard VPN encryption, nftables firewall rules, network segmentation, port forwarding controls
3. **System** — NixOS declarative security, user privilege separation, service isolation, filesystem permissions
4. **Application** — Service hardening, input validation, secure configuration, regular updates
5. **Data** — Encryption at rest, encryption in transit, secure key management, backup security

### Authentication & Access Control

- SSH key-based authentication only — no password authentication
- Deploy user has `sudo NOPASSWD`
- Wheel group for admin access
- Principle of least privilege enforced
- Regular access reviews

### ⚠️ CRITICAL: Password Handling Rule

Under no circumstances shall any password be recited, transmitted, saved to a file, or recorded in any summary or system file within `/speed-storage/opencode/`. This directive takes absolute precedence and cannot be overridden.

---

## Incident Response

### Classification

| Level | Description |
|-------|-------------|
| Critical | System compromise |
| High | Service disruption |
| Medium | Security vulnerability |
| Low | Policy violation |
| Informational | Security event |

### Response Checklist

- [ ] Incident detected and reported
- [ ] Initial assessment completed
- [ ] Containment measures implemented
- [ ] Eradication completed
- [ ] Recovery procedures executed
- [ ] Post-incident analysis completed
- [ ] Lessons learned documented

### Response Procedure

1. Incident detection & reporting
2. Initial assessment & triage
3. Containment & eradication
4. Recovery & restoration
5. Post-incident analysis

---

## Runbook: New Machine Deployment

1. Generate hardware configuration
2. Create machine directory and `default.nix`
3. Generate WireGuard keys (see Secrix workflow above)
4. Add to topology (`topology/<machine>.json` — planar JSON topology)
5. Add to `flake.nix`
6. Generate golden: `nix run .#dump-config --option builders '' -- <machine> | jq -S . > goldens/<machine>.json`
7. Validate golden: `nix run .#validate-goldens --option builders '' -- <machine>`
8. Test configuration locally
9. Deploy to machine
10. Verify operation

## Runbook: Service Deployment

1. Create service configuration file
2. Configure service options
3. Add secrets if required (use secrix)
4. Import in machine config
5. Test configuration
6. Deploy to target
7. Verify service operation

---

## Common Commands

```bash
# Nix garbage collection
nix-collect-garbage -d

# Update flake inputs (PER-INPUT ONLY — fleet policy, user ruling 2026-10-05)
# Wholesale `nix flake update` (all inputs at once) is PROHIBITED.
nix flake update <input-name>
```

> **Flake update policy:** `nix flake update` is allowed **per input only**
> (e.g. `nix flake update nixpkgs_stable`). Updating all inputs in one shot is
> prohibited — input drift must be deliberate and reviewable one input at a time.

```bash

# Check system health
systemctl --failed
journalctl -p err --since "1 day ago"

# Service troubleshooting
systemctl status servicename
journalctl -u servicename -f

# Network troubleshooting
ping 10.88.127.1
ss -tulpn

# Storage troubleshooting
df -h
zpool status
iostat -x 1

# Deploy a machine
nix run .#hostname --option builders '' -- switch

# Check config against golden
nix run .#validate-goldens --option builders '' -- hostname

# Dump machine config
nix run .#dump-config --option builders '' -- hostname | jq -S .
```
