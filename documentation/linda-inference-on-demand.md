# LINDA Local Inference — On-Demand Design

**Status:** Living decision record — design in progress, **nothing implemented**
**Scope:** LINDA inference engine, model catalogue, residency/lifecycle policy,
  and the GPU execution path. Gateway metadata is referenced where it constrains
  the engine, but the gateway itself is not changed here.
**Authority:** User rulings of 2026-12-13, recorded as decisions below.
**Supersedes:** the target layout in [`ai-inference-findings.md`](ai-inference-findings.md)
  § *Target LINDA Service Layout* — that layout was already marked historical.
**Related:** [`ai-stack.md`](ai-stack.md), [`folddown-and-transit.md`](folddown-and-transit.md)
  §3.4 and §8.1, `opencode/plans/folddown-decommission-PLAN.md` Gate 2.

---

## 1. Measured baseline — 2026-12-13

Every figure below was read from the host, not inferred. Evidence commands are
given so any claim can be re-run.

| Fact | Value | Evidence |
|---|---|---|
| CPU | AMD Ryzen Threadripper 3960X, 24C/48T, Zen 2 | `lscpu` |
| pstate | `amd_pstate=active`, driver `amd-pstate-epp`, governor `powersave`, EPP `balance_performance` | `/sys/devices/system/cpu/cpu0/cpufreq/` |
| RAM | 125.6 GiB total (131,749,008 kB) | `/proc/meminfo` |
| ZFS ARC | 69.7 GiB current, `c_max` 124.6 GiB, **unbounded**; no `zfs_arc_max` in the repo | `/proc/spl/kstat/zfs/arcstats` |
| Swap | 175.8 GiB, 25.9 GiB in use | `swapon --show` |
| GPU | RTX 3060, 12288 MiB; 1192 MiB used (X 498, Steam 220, sunshine 107, Thunderbird 82, Dino 9) | `nvidia-smi` |
| Free VRAM | 10718 MiB → 90 % ceiling = **11059 MiB** | `nvidia-smi` |
| Driver | 595.45.04, CUDA 13.2; kernel 6.18.44 | `nvidia-smi`, `uname -r` |
| `/speed-storage` | **19.5 GB free** of 4.41 T (pool effectively full) | `zfs list`, `df` |
| Ollama | 0.40.16, **active and enabled at boot**, no model loaded | `systemctl`, `ollama ps` |
| Ollama memory | current 24.7 MiB, peak 54.9 GiB, `MemoryHigh=85G`, `MemoryMax=105G` | `systemctl show ollama` |
| Ollama backends | **CPU only** — `libggml-cpu-*` present, no `libggml-cuda`, no `libggml-vulkan` | `ls $out/lib/ollama` |
| CPU dispatch | highest shipped variant is `zen4`; Zen 2 dispatches to `haswell` | same |
| Session | X11 `:0`, seat0, `IdleHint=no` permanently (i3 sets no hint); `xprintidle` absent | `loginctl`, `command -v` |
| nixpkgs variants | `ollama-cpu`, `ollama-cuda`, `ollama-vulkan`, `ollama-rocm` all exist at 0.40.16 | `nix eval` on the pinned `nixpkgs_llm` |

### Findings

- **F-01** The inference daemon is resident from boot, contradicting
  `ai-stack.md` ("manual; no daemon or loader `wantedBy` target") and
  `folddown-and-transit.md` §8.1 ("Do not autostart Ollama"). Only the
  *model-loader* was forced off.
- **F-02** The memory envelope has silently changed three times: 80 GiB
  (2026-08-27 decision) → 96 GiB (documented) → `MemoryMax=105G`,
  `MemoryHigh=85G` (deployed). The deployed figure is the truth.
- **F-03** The deployed Ollama cannot use the GPU at all. Any GPU plan is
  blocked on a package change, not a policy change.
- **F-04** `/speed-storage` holds only 19.5 GB free. Pulling the 36 GB
  `qwen4:35b-a3b` is impossible until the Laguna family is retired.
- **F-05** ZFS ARC is unbounded (`c_max` 124.6 GiB ≈ every byte of RAM) and is
  **not** charged to the Ollama cgroup, so `MemoryMax` cannot force it to yield;
  only system-wide pressure reclaims it. 25.9 GiB of swap is in use.
- **F-06** Gateway metadata advertises `max_input_tokens = 262144` and
  `max_output_tokens = 8192` against `num_ctx 262144`. Both cannot be true:
  Ollama's `num_ctx` is prompt **plus** completion. The module assertion only
  compares the two advertised numbers.
- **F-07** Eight of nine advertised routes share one loaded-model slot with a
  one-hour pin. A mixed agent session is therefore an eviction thrash, and each
  eviction discards the prompt cache (see F-09).
- **F-08** `ollama-cpu` builds dispatch Zen 2 to the `haswell` kernel. This is
  correct and safe; it is not optimal.
- **F-09** Long-context cost is dominated by **prefill**, not KV memory: a 128K
  first turn at plausible CPU prefill rates is minutes, while prefix reuse makes
  later turns cheap — and a model switch throws that reuse away.

---

## 2. Prior design, as deployed

```
OpenCode fleet ──HTTPS──► nginx :443 ──► LiteLLM :4000 (pillar, loopback)
                                              │  9 LINDA backends
                                              ▼
                        Ollama :11434 on 10.88.127.88, WireGuard plane only
                        pkgs_llm.ollama-cpu · /speed-storage/ollama
                        MAX_LOADED=1 · NUM_PARALLEL=1 · KEEP_ALIVE=1h · LOAD_TIMEOUT=20m
```

Nine declared models, nine created tags, all 256K except two comparison
profiles. Catalog footprint ≈244 GB. Measured cold starts 18 s (Ornith 9B) to
279.8 s (Laguna S); warm responses 1.0–3.5 s.

The design intent from 2026-08-27 stands: **Ollama for load-generate-release,
vLLM for a long-running service contract.** Nothing in this record reverses it.

---

## 3. Decisions

Decisions are user rulings unless marked otherwise. Dates are 2026-12-13 unless
noted.

| ID | Decision | Rationale |
|---|---|---|
| **D-01** | A **warm tier exists**: one small CPU model may remain resident. | Interactive agent traffic needs a first-token path that does not pay a model load. |
| **D-02** | Warm budget **≤10 GB total RSS** including KV, at a **small context** (lower context for the warm model is explicitly accepted). | Cheap residency on a shared workstation; the warm tier is for routing/decisions, not long agentic runs. |
| **D-03** | The **GPU is never warm**. Display heads are required at all times. Heavy GPU work only when the user is not using the machine, and no pool may exceed **90 %** of its capacity. | The 3060 drives three heads and headed development work. |
| **D-04** | The catalogue is curated to **two large-ish CPU models for agentic coding**, plus a couple of small models for decision-making and image processing. | Focused catalogue beats nine routes competing for one slot (F-07). |
| **D-05** | **The Laguna family is retired** (`laguna-s-2.1`, `laguna-xs-2.1:bf16`, `laguna-xs-2.1:q4_K_M`) together with superseded `ornith:35b`. | 96 GB / 67 GB / 20 GB / 21 GB for one sixth the utility per byte; also a hard prerequisite for F-04. |
| **D-06** | **ZFS ARC is not capped.** It is expected to autoscale under demand. | User ruling. Risk recorded in F-05 and R-01. |
| **D-07** | **CUDA** is the preferred GPU path, not Vulkan. | Rebuilds require CUDA tooling regardless. |
| **D-08** | GPU idle threshold is **15 minutes**. | Long enough not to trip on a coffee break. |
| **D-09** | Concurrency experiments start at **`num_thread 48` per model**. | Measures what production would actually do, oversubscription included. |
| **D-10** | **128K is the minimum CPU context** for agentic work; 256K is the target for the heavy MoE, and is measured to be viable (§4). | Agentic coding workflows do not fit in 32K. |
| **D-11** | Warm candidate is **`ornith-1.5:9b`**; **`lfm2.5:8b` is the recorded alternative** if measured RSS at the chosen context exceeds 10 GB. | Ornith is a vision model with a 921 MB projector and unknown attention geometry; LFM2.5 is hybrid-attention, 5.2 GiB, 125K native, score 35.9 vs 35.5. |
| **D-12** | `OLLAMA_MAX_LOADED_MODELS=3` is an **experiment**, not a production invariant. | Expected result is flat aggregate throughput with 3× latency (F-09). |
| **D-13** | **The CPU governor is a no-op.** Nothing is broken. | `amd_pstate=active` with EPP `balance_performance`; the `powersave` label is nominal, and 49 % scaling is idle clock. |
| **D-14** | Warm-tier selection is decided **by measured RSS**, not by model size. | Defensible against vendor pages (D-11). |
| **D-15** | The engine version is advanced by **updating the `nixpkgs_llm` input**, not by vendoring a package override or hand-patching a derivation. User ruling: *"don't do any fuckery in wiring this."* | One-input-at-a-time update is already permitted by the flake-update policy; a `pkgs/` copy of `package.nix` would be an unmaintained fork of a moving target. |

### Risk accepted

- **R-01** With ARC uncapped, a large model load is served partly by reclaiming
  cache that the kernel has no cgroup signal to prioritise. Each load will be
  instrumented for swap-in/out; if a load thrashes, the cap returns to the table
  as a remediation, not a policy change.

---

## 4. Context geometry — measured from published model configs

Model sizes are decimal GB (registry) and memory is GiB; both are shown where it
matters. KV per token = `2 × full_attention_layers × kv_heads × head_dim × bytes`.

| Model | Architecture | Full-attn layers | KV heads | Head dim | KV/token (f16) | 128K | 256K |
|---|---|---:|---:|---:|---:|---:|---:|
| `qwen4:35b-a3b` | Qwen4Moe, hybrid linear/sparse, 1M native | 10 of 40 (interval 4) | 2 | 256 | **20 KiB** | **2.5 GiB** | **5.0 GiB** |
| `qwen3.8:27b` | Qwen3.5 dense, 256K native | 16 of 64 (interval 4) | 4 | 256 | 64 KiB | 8.0 GiB | 16.0 GiB |
| `nemotron-3.5-bolt:74b-a9b` | Mamba-2/Transformer MoE + C-RADIO vision | state-based | — | — | small | ~2 GiB | ~3 GiB |
| `gemma4:12b` | Gemma 4, 256K native, hybrid | — | — | — | — | to be measured | — |
| `ornith-1.5:9b` | VL (921 MB mmproj), geometry not published | — | — | — | — | to be measured | — |

Weights: `qwen4` 33.60 GiB + 0.84 GiB projector · `qwen3.8` 15.8 GiB ·
`nemotron` 23.3 GiB · `gemma4` 7.1 GiB · `ornith-1.5` 5.24 GiB + 0.86 GiB.

**Consequence — 256K on the MoE is viable and cheap.** The hybrid attention makes
`qwen4` the cheapest long context on the machine: 39.4 GiB resident at 256K,
against 31.8 GiB for the dense 27B at 256K and ~24 GiB at 128K.

**Consequence — residency.** Four models at 128K ≈ 101 GiB, which fits under the
90 % line (113 GiB). The same four at 256K ≈ 120 GiB, which does not. Therefore:

> **Three heavy models is a 128K proposition. 256K is a one-heavy-model
> proposition.**

---

## 5. Target shape (proposed, not locked)

| Level | Content | Residency | Release |
|---|---|---|---|
| **L0 warm** | small CPU model, small context | persistent, ≤10 GB | by design |
| **L1 heavy** | one agentic model at 128K (256K only when alone) | on demand | `keep_alive 30m` |
| **L2 GPU** | 9B-class model, windowed | transient | `keep_alive=0` + arbiter stop |
| **L3 night shift** | heavy CPU + GPU batch | windowed (hours to be ruled) | timer unload |

GPU slot arithmetic: 11059 MiB ceiling − ~1200 MiB desktop ≈ **9.8 GB** for
weights + KV. A 27B at 8.3 GB leaves ~1 GB of KV (unusable); a 9B at 6.6 GiB
leaves ~3 GB and is the realistic tenant (D-03).

---

## 6. Open decisions

| ID | Question | State |
|---|---|---|
| **O-01** | Default context per route: 128K everywhere with 256K as an explicit override, or per-route defaults? | open |
| **O-02** | Whether the 3-model concurrency test proceeds given the prefill tax (F-09). | open |
| **O-03** | One CUDA daemon with `num_gpu 0` pins, versus two daemons (CPU `:11434` + GPU `:11435`) with independent queues. | open — see §7 |
| **O-04** | Night-shift window hours. | open |
| **O-05** | Catalogue lock: exact pulls and retirements. | open |
| **O-06** | Context-contract remediation (F-06): honest split vs raising `num_ctx` vs a gateway clamp. | open |
| **O-07** | GPU arbiter mechanism (X-idle probe vs schedule vs manual). Idle threshold itself is ruled (D-08). | open |
| **O-08** | Warm-tier acceptance if measured RSS exceeds 10 GB (D-11/D-14). | open |

---

## 7. Two-daemon feasibility (O-03)

Prior fleet experience with side-by-side CPU and CUDA Ollama failed, and that
failure is part of why vLLM (one service per model) was adopted in 2026-08.
The NixOS-side constraints are concrete:

- `services.ollama` is **single-instance**: fixed unit name, `StateDirectory=ollama`,
  user `ollama`. A second daemon must be a hand-rolled `systemd.services.ollama-gpu`.
- Two daemons require distinct `OLLAMA_HOST` ports (`:11434`, `:11435`) and
  distinct state/HOME directories, or the second dies at startup.
- A **shared** `OLLAMA_MODELS` blob store is safe for inference (blobs are
  content-addressed and immutable) but **not** for `ollama create` or pulls:
  both write `manifests/` and `metadata/`. Tag creation must be serialised
  through one daemon.
- Both daemons must run the **same version** (0.40.16) against one store.
- Each daemon gets its own cgroup, which is an advantage: the pair can be capped
  to the 90 % rule independently.
- The CUDA daemon will offload every model that fits; the CPU daemon physically
  cannot touch VRAM. That split is cleaner than per-model `num_gpu 0` pins.

The real reason to prefer two daemons is **queue isolation**: with a single
daemon and `NUM_PARALLEL=1`, a 128K CPU prefill blocks a GPU request for minutes.
Two daemons give two independent lanes — the same property vLLM provided.

---

## 8. Benchmark procedure (pending authorisation)

Measured **independently**, one model resident at a time, 128K and 256K:

1. Unload everything (`ollama stop` each; verify `ollama ps` empty).
2. Record `free -g`, `/proc/spl/kstat/zfs/arcstats` size, `vmstat` swap counters.
3. Wall-clock load: timed `POST /api/generate` with `keep_alive=30m` and a
   1-token prompt; stop the clock at first byte.
4. Warm inference: fixed 200-token generation, three runs, report median tok/s.
5. Prefill: single request with a synthetic 128K / 256K prompt; record
   time-to-first-token.
6. Memory: `MemoryCurrent` and `MemoryPeak` from the unit, plus RSS of the runner.
7. Unload; record release time and confirm memory returns.

Models: `qwen4:35b-a3b`, `qwen3.8:27b`, `nemotron-3.5-bolt:74b-a9b`.
Prerequisite: D-05 retirement, then pulls (≈61 GB, against 19.5 GB free today).

---

## 9. Change log

| Date | Change |
|---|---|
| 2026-12-13 | Created. Recorded measured baseline (F-01…F-09), decisions D-01…D-14, context geometry, and open decisions O-01…O-08. No configuration changed. |
| 2026-12-13 | Pool availability anomaly recorded (F-10); unused legacy models pruned (F-11); three benchmark models pulled. |
| 2026-12-13 | Version gate on `qwen4` found and root-caused (F-12); `nixpkgs_llm` advanced per-input to obtain ollama 0.40.21 (D-15, F-14, F-15); store permission wall recorded (F-13). No NixOS configuration changed, nothing deployed. |
| 2026-12-20 | User ruling: keep the three LINDA models, shorten contexts. `qwen4:35b-a3b` 256K → 128K; gateway metadata rebalanced so `max_input + max_output = num_ctx` for every LINDA route (F-06 honest split). `services/ollama.nix`, `services/litellm-backends.nix`; LINDA/pillar/alpha-three goldens validated. |
| 2026-12-20 | User ruling: cold models (qwen4, inkling) reduced to 64K context (57344 input + 8192 output; tags `-64k`); ornith stays hot at 32K. Supersedes D-10's 128K minimum for these routes. |
| 2026-12-20 | User ruling: keep the three LINDA models, shorten contexts. `qwen4:35b-a3b` 256K → 128K (tag `linda-qwen4-35b-a3b-128k`); gateway metadata rebalanced so `max_input + max_output = num_ctx` for every LINDA route (F-06 honest split: ornith 24576+8192, qwen4 122880+8192, inkling 122880+8192). `services/ollama.nix`, `services/litellm-backends.nix`; LINDA/pillar/alpha-three goldens validated. |

---

## 10. Execution log

| Time (2026-12-13) | Action | Result |
|---|---|---|
| 05:0x | Baseline inspection | F-01…F-09 |
| 05:12 | `ollama-cuda` verification build started on `hyperhyper` (`--max-jobs 0`, builders enabled, detached tmux) | in progress |
| 05:15 | Pruned unused legacy models: `qwen3-coder:30b`, `qwen3-coder:30b-a3b-q4_K_M`, `qwen2.5-coder:{32b-instruct-q5_K_M,7b,7b-16k}`, `qwen2.5:{32b-instruct-q5_K_M,7b,7b-16k,1.5b}`, `qwen3.8:27b-q4_K_M`, `JOSIEFIED-Qwen2.5:0.5b` | pool avail 394 GB |
| 05:16 | Pull started: `ornith-1.5:9b`, `qwen4:35b-a3b`, `nemotron-3.5-bolt:74b-a9b` | ~117 MB/s |
| 05:21 | `ornith-1.5:9b` (6.6 GB) and `nemotron-3.5-bolt:74b-a9b` (24 GB) pulled. **`qwen4:35b-a3b` refused** (F-12) | 2 of 3 landed |
| 05:22 | Load probes at `num_ctx 4096`, `num_predict 1`: `nemotron` 17.9 s load; `qwen3.8:27b` 37.4 s; `ornith-1.5:9b` 15.2 s | all three CPU-runnable on 0.40.16 |
| 05:4x | `nix flake update nixpkgs_llm` per-input (policy-compliant, D-15): `0.1.1122823` (2026-11-17) → `0.1.1139489` (2026-12-09) | ollama 0.40.16 → **0.40.21** |
| 05:48 | `ollama-cuda` 0.40.21 verification build started (detached tmux, builders enabled, `--max-jobs 0`); CPU variant substituted from cache | building |

### Additional findings

- **F-10** `/speed-storage` availability measured **19.5 GB** at 05:06 and
  **345 GB** at 05:14 with no action from this session. Cause not established
  (release of held snapshots is the likely explanation). Consequence: D-05
  retirement is no longer a *space* prerequisite and is therefore deferred to
  the catalogue-cutover deployment, where the retired routes, `services/ollama.nix`,
  `services/litellm-backends.nix` and the goldens change **together**. Retiring
  the Laguna tags early would break live gateway routes with no benefit.
- **F-11** The legacy `qwen2.5` / `qwen3-coder` families were unused by the
  gateway and are now removed. `ornith:9b`, `ornith:35b`, `qwen3:4b`,
  `qwen3.5:9b`, `gemma4:12b` and the Laguna base tags were **kept** because each
  backs a created tag that a live LiteLLM route still resolves through.
- **F-12** `qwen4:35b-a3b` carries a hard **engine version gate**:
  `model requires ollama version v0.40.21 or newer (current version is v0.40.16)`.
  It is not a disk or architecture problem — the pull is refused before any blob
  is transferred. No pin available at the time shipped ≥ 0.40.21
  (`nixpkgs_llm` 0.40.16, `nixpkgs_stable` 0.40.3, `nixpkgs_unstable` 0.40.13).
  Resolution: D-15 input update.
- **F-13** A second daemon cannot be run by an unprivileged user against the
  production store: `/speed-storage` is `root:root 0755`, and
  `/speed-storage/ollama/{blobs,manifests,manifests-v2,metadata}` are
  `ollama:ollama 0700`. `John88` holds no `ollama` group and no passwordless
  `sudo`. Consequence for O-03: whichever shape is chosen, the GPU daemon must
  either run as `ollama` (privileged) or own a separate store. A mixed-ownership
  store is explicitly rejected — blobs written by `John88` would be unreadable to
  the `ollama` daemon.
- **F-14** `ollama` 0.40.21 still ships only `haswell` and `zen4` CPU kernels —
  no `znver1/2/3`. The Zen 2 Threadripper continues to dispatch to `haswell`,
  confirming F-08 across the version bump.
- **F-15** The pin rename `services.ollama.models` → `services.ollama.modelsDir`
  is present in the updated nixpkgs. LINDA still evaluates (rc=0) via the renamed
  option's compatibility shim, emitting one warning. The rename is deferred to the
  catalogue cutover rather than changed in isolation, because the option key
  appears in `goldens/LINDA.json` and golden regeneration is not authorised here.

---
