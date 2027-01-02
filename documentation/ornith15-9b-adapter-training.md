# ornith15-9b adapter training

Reference document for fine-tuning `ornith-1.5:9b` (Qwen3.5-based, 9B, Q4_K_M in the
fleet) into a "nix native" model and deploying the result on LINDA.

Status: first adapter trained and deployed to LINDA on the experimental
`linda-ornith15-9b-nix-128k` lane; fleet default unchanged. Companion docs:
`linda-inference-on-demand.md` (runtime lanes), `harness-context-budget.md`
(prompt budgets). Survey of the local corpus:
`/speed-storage/bargman-tech/OVERSIGHT/` (explore task, 2026-12-22).

## 1. The decisive constraint: Ollama no longer takes adapters

Ollama removed LoRA adapter support in 0.34.1 (PR #14969, 2026-09-15); the
`ADAPTER` Modelfile instruction is rejected, and `ollama create` no longer
converts safetensors or quantizes GGUF. LINDA runs 0.40.21, so:

- **No `ADAPTER` line.** Old models carrying an adapter layer still load with a
  deprecation warning, but nothing new can be created.
- The supported path is: train LoRA/QLoRA -> **merge** into the base weights ->
  convert to GGUF -> quantize with llama.cpp -> import the merged GGUF with
  `FROM` -> `ollama create`.
- Alternative: serve base + adapter at runtime with `llama-server --lora`
  (llama.cpp still supports GGUF LoRA). This bypasses Ollama entirely - useful
  for A/B experiments, not for the fleet.

Consequence for the catalogue: a fine-tuned model is a **full new weights blob**
(merged + quantized), i.e. ~5-9 GB per variant - it behaves like any other base
model for the scheduler, and can be cloned into a second lane exactly like the
current CPU clone if it must coexist with another tag over the same weights.

## 2. Hardware and method

LINDA: RTX 3060 12 GB + 125 GB RAM. Published QLoRA minimums (Unsloth's
requirements table): 9B = **6.5 GB** for 4-bit QLoRA, 24 GB for 16-bit LoRA.
Unsloth's Qwen3.5 notes say the Small series (up to 9B) runs in 12 GB. So:

- **QLoRA (4-bit NF4) is the method.** 16-bit LoRA does not fit.
- Start: `r = 16`, `lora_alpha = 16`, dropout 0, all linear layers including MLP
  (attention-only LoRA underperforms), lr ~2e-4, cosine schedule, seq length
  2048 for the first run (raise only after measuring VRAM), per-device batch
  1-2 with gradient accumulation 4-8, gradient checkpointing on.
- Training on LINDA evicts the resident Ollama models (it needs the GPU). Do
  training when the GPU lane is not needed, or leave `ollama-hot-models` alone
  and accept the eviction; the hot pin comes back on the next Ollama start.
- Keep datasets and checkpoints on `/speed-storage` (LINDA's root is tmpfs).

## 3. Toolchain under the current framework

Nixpkgs (unstable, checked 2026-12-22) already packages the trainer:

- `python313Packages.unsloth` 2026.11.4 (+ `unsloth-zoo`)
- `llama-cpp` - provides `llama-quantize`, `llama-server`, `llama-cli`
- `convert_hf_to_gguf.py` is not packaged as a binary; run it from a llama.cpp
  source checkout (e.g. `inputs.llama-cpp` pinned to the same version as the
  `llama-cpp` package, or the repo at `/speed-storage/repo` if a checkout exists).

Axolotl is not in nixpkgs; TRL+PEFT are, but Unsloth is the only trainer with
published 12 GB support for a 9B QLoRA and it exports merged GGUF directly
(`save_pretrained_gguf`), which is exactly the path Ollama still accepts.
Recommendation: **Unsloth**, with plain PEFT/TRL as fallback if qwen35 support
regresses.

### Example: training devShell

```nix
# shells/training.nix (illustrative; not wired)
{ pkgs, ... }:
pkgs.mkShell {
  packages = [
    (pkgs.python313.withPackages (ps: [
      ps.unsloth
      ps.unsloth-zoo
      ps.datasets
      ps.transformers
      ps.peft
      ps.trl
      ps.jsonschema
    ]))
    pkgs.llama-cpp
    pkgs.jq
  ];
  shellHook = ''
    export HF_HOME=/speed-storage/bargman-tech/training/hf
    export CUDA_VISIBLE_DEVICES=0
  '';
}
```

Note: CUDA-enabled torch comes from the nixpkgs python package set (the same
`cudaSupport = true` instance the Ollama CUDA build uses); if the packaged
`unsloth` pulls a CPU torch, override `torch` to the CUDA variant in the shell.

## 4. Training data

### 4.1 Sources found locally

Survey of `/speed-storage/bargman-tech/OVERSIGHT/` (105 recorded projects):

| Source | Path | Value |
|---|---|---|
| opencode session DBs (SQLite, zstd) | `/speed-storage/LLM-END/conversation-logs/sessions/2026-12-16/opencode-{1,2}/opencode.db.zst` | Largest Nix-heavy agent sessions; needs the extractor below; contains a `credential` table - never select it |
| Claude Code transcripts (JSONL) | `/speed-storage/LLM-END/conversation-logs/sessions/2026-12-16/claude/projects.tar.zst` (130 files) | Closest to ready-made chat data; scrub before use |
| Nix session transcript | `/speed-storage/LLM-END/RESEARCH/game-engine-inference/session-ses_26f1.md` | Best single Nix session, 407 KB |
| Nix corpus | 1,111 `.nix` files / 4.35 MB across projects | Continued pretraining / style, not instruction pairs |
| Fleet convention docs | `NixOS-Configuration/documentation/` (479 KB), AGENTS.md files | Style conditioning |
| Goldens | `NixOS-Configuration/goldens/*.json` | Held-out eval reference |
| Extractor | `/speed-storage/bargman-tech/LLM-CORE/nix/scripts/extract-sessions.nix` | Read-only opencode DB -> JSONL exporter, built for a training corpus |

No LoRA/training/eval code exists in the corpus; the training layer is written
from scratch. nixpkgs checkouts under `/speed-storage/bargman-tech/` are a much
larger Nix corpus if needed.

### 4.2 Pipeline

```
opencode.db / claude JSONL / markdown logs
  -> extract sessions (extract-sessions.nix, read-only)
  -> pair messages into examples (user -> assistant, multi-turn kept whole)
  -> drop tool-call noise, non-Nix topics, boilerplate
  -> scrub secrets/PII (credentials table never read; gitleaks on text)
  -> dedupe (exact + near-dup)
  -> length filter against the token budget
  -> split train/val/test
  -> validate (section 5)
  -> train.jsonl / val.jsonl / test.jsonl
```

Keep group splits by session/project, not random lines, so near-duplicate
turns of one conversation do not land in both train and test.

## 5. Ensuring the JSONL is correct

Use the OpenAI chat shape (native for Unsloth/TRL):

```json
{"messages":[{"role":"system","content":"..."},{"role":"user","content":"..."},{"role":"assistant","content":"..."}]}
```

Validation is layered - each layer catches a different class of error:

1. **Structural schema** - one JSON object per line; `messages` non-empty;
   every message has `role` + string `content`; roles in
   `system|user|assistant`; conversation starts with `system` or `user`;
   user/assistant alternate; ends with `assistant`; at least one assistant
   message; no extra keys; UTF-8, no BOM, no blank lines.
2. **Chat-template dry run** - the decisive check: the *model's own*
   tokenizer must accept every example.
   `tokenizer.apply_chat_template(messages, tokenize=True)` must succeed and
   the result must fit the training budget (`max_seq_length`); report
   truncation counts. A template that renders but produces > budget tokens is
   a silent data loss bug, so fail hard instead of truncating.
3. **Content hygiene** - empty/whitespace-only contents, exact duplicates
   (hash), near-duplicates (MinHash/`datasets` dedupe), secret patterns
   (`gitleaks`/`trufflehog` on the text), PII review, and filtering of
   examples where the assistant turns are tool JSON or error dumps.
4. **Split integrity / decontamination** - no example from the eval set may
   appear in train (exact and fuzzy match); group split by session.
5. **Token statistics** - percentiles of length, assistant-token share,
   role histogram; compare against the target budget.

### Example validator

```python
#!/usr/bin/env python3
# validate-jsonl.py: structural + template + length checks for chat JSONL.
import json, sys
from collections import Counter
from transformers import AutoTokenizer

path, max_len = sys.argv[1], int(sys.argv[2])
tok = AutoTokenizer.from_pretrained("ornith-1.5-9b")  # local HF mirror of the base

errors, lengths, assistant_tokens = Counter(), [], 0
n = 0
with open(path, encoding="utf-8") as f:
    for n, line in enumerate(f, 1):
        try:
            row = json.loads(line)
        except json.JSONDecodeError:
            errors["invalid_json"] += 1
            continue
        msgs = row.get("messages")
        if not msgs:
            errors["missing_messages"] += 1
            continue
        roles = [m.get("role") for m in msgs]
        if any(r not in ("system", "user", "assistant") for r in roles):
            errors["bad_role"] += 1
        if any(not isinstance(m.get("content"), str) or not m["content"].strip() for m in msgs):
            errors["empty_content"] += 1
        if roles[0] not in ("system", "user") or roles[-1] != "assistant":
            errors["bad_bounds"] += 1
        if "assistant" not in roles:
            errors["no_assistant"] += 1
        try:
            ids = tok.apply_chat_template(msgs, tokenize=True)
        except Exception:
            errors["template_failure"] += 1
            continue
        if len(ids) > max_len:
            errors["too_long"] += 1
        lengths.append(len(ids))
        assistant_tokens += sum(
            len(tok.apply_chat_template([m], tokenize=True)) for m in msgs if m["role"] == "assistant"
        )

lengths.sort()
pct = lambda p: lengths[min(len(lengths) - 1, int(len(lengths) * p))] if lengths else 0
print(f"examples={n} errors={dict(errors)}")
print(f"tokens p50={pct(.5)} p90={pct(.9)} p99={pct(.99)} max={lengths[-1] if lengths else 0}")
print(f"assistant_tokens={assistant_tokens}")
sys.exit(1 if errors else 0)
```

Quick structural pass without python:

```bash
jq -c 'select(.messages) | .messages' train.jsonl >/dev/null   # every line parses
jq -r '.messages[].role' train.jsonl | sort | uniq -c          # role histogram
```

Wire the validator as a flake check so a bad dataset cannot reach training:

```nix
checks.x86_64-linux.dataset-ornith-nix = pkgs.runCommand "check-dataset" { } ''
  ${pkgs.python313.withPackages (ps: [ ps.transformers ])}/bin/python \
    ${./scripts/validate-jsonl.py} ${./datasets/ornith-nix/train.jsonl} 8192
  touch $out
'';
```

(Point the tokenizer at a local copy of the base model; no network in checks.)

## 6. Training run

```bash
# /speed-storage/bargman-tech/nix-training/run-qlora.sh
set -euo pipefail
OUT=/speed-storage/bargman-tech/nix-training
python train-qlora.py \
  --base ornith-1.5:9b-hf \
  --train "$OUT/datasets/train.jsonl" \
  --val "$OUT/datasets/val.jsonl" \
  --out "$OUT/adapters/run-$(date +%Y%m%d-%H%M)" \
  --r 16 --alpha 16 --seq 2048 \
  --batch 2 --grad-accum 8 --lr 2e-4 --epochs 2
```

Sketch of the Unsloth loop (`train-qlora.py`):

```python
from unsloth import FastLanguageModel
from datasets import load_dataset
from trl import SFTTrainer, SFTConfig

model, tok = FastLanguageModel.from_pretrained(
    "ornith-1.5:9b-hf", max_seq_length=2048, load_in_4bit=True,
)
model = FastLanguageModel.get_peft_model(
    model, r=16, lora_alpha=16, lora_dropout=0.0,
    target_modules=["q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj"],
    use_gradient_checkpointing="unsloth",
)
ds = load_dataset("json", data_files={"train": "datasets/train.jsonl", "val": "datasets/val.jsonl"})
trainer = SFTTrainer(
    model=model, tokenizer=tok,
    train_dataset=ds["train"], eval_dataset=ds["val"],
    args=SFTConfig(output_dir="adapters/run", num_train_epochs=2,
                   per_device_train_batch_size=2, gradient_accumulation_steps=8,
                   learning_rate=2e-4, logging_steps=10, save_steps=200,
                   max_length=2048),
)
trainer.train()
model.save_pretrained("adapters/final")   # PEFT adapter only
```

Checkpoint discipline: keep every run directory (adapter + config + dataset
hash) so a deployment can be reproduced; write the dataset `sha256sum` next to
the adapter.

## 7. Export and deploy into the fleet

```bash
# 1. merge (16-bit base + adapter; needs >12 GB RAM, not VRAM)
python - <<'PY'
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer
base = AutoModelForCausalLM.from_pretrained("ornith-1.5:9b-hf", torch_dtype="bfloat16")
model = PeftModel.from_pretrained(base, "adapters/final").merge_and_unload()
model.save_pretrained("merged/ornith15-9b-nix")
AutoTokenizer.from_pretrained("ornith-1.5:9b-hf").save_pretrained("merged/ornith15-9b-nix")
PY

# 2. convert + quantize (llama.cpp tooling; Ollama no longer does this)
python convert_hf_to_gguf.py merged/ornith15-9b-nix --outtype f16 --outfile ornith15-9b-nix-f16.gguf
llama-quantize ornith15-9b-nix-f16.gguf ornith15-9b-nix-q4_k_m.gguf Q4_K_M

# 3. import into Ollama
cat > Modelfile <<'EOF'
FROM ./ornith15-9b-nix-q4_k_m.gguf
PARAMETER num_ctx 131072
PARAMETER num_thread 38
PARAMETER num_gpu 33
EOF
ollama create linda-ornith15-9b-nix-128k -f Modelfile
```

Unsloth shortcut: `model.save_pretrained_gguf("gguf/out", tok, quantization_method="q4_k_m")`
does merge+convert+quantize in one call - but the base must be 16-bit for the merge
and the converter must know the qwen35 architecture (check llama.cpp support first;
`convert_hf_to_gguf.py` is the authority).

### Catalogue entry

Add the profile to `services/linda-ollama-models.nix` so Ollama, LiteLLM and
the fleet matrix pick it up from one place. A profile that declares `gguf`
also declares its local base tag: `services/ollama.nix` derives
`localBaseModels` from it, so the base tag, blob hash and profile cannot
skew, and `ollama-local-models-ownership` hands the source file to the
`ollama` user (no manual `sudo chown`):

```nix
  linda-ornith15-9b-nix-128k = {
    tag = "linda-ornith15-9b-nix-128k";
    base = "linda-ornith15-9b-nix-q4";   # imported GGUF wrapped as a base tag
    gguf = {
      source = "/speed-storage/bargman-tech/nix-training/work/gguf/ornith15-9b-nix-q4_k_m.gguf";
      sha256 = "13726114a7de13e4433ca0821268ce156454a0fbbc28186824aa79372afe0597";
    };
    generation = true;                  # fitness picks it up without tag guessing
    numCtx = 131072;
    numThread = 38;
    maxOutputTokens = 4096;
    timeout = 300;
    supportsFunctionCalling = true;
    numGpu = 33;
    sampling = { temperature = 0.6; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 0.0; repeatPenalty = 1.0; };
  };
```

The host change is the deployment step: review the diff and rebuild. The
`ollama create` / profile services then run at boot (or on daemon restart),
and LiteLLM plus the agents are regenerated from the same catalogue.

Caution: `ollama-create-profiles` recreates every non-clone tag from a
Modelfile on each Ollama start. A fine-tuned model must be imported as a
**base** (the GGUF wrapped as `linda-ornith15-9b-nix-q4`), not recreated from a
Modelfile that points at `ornith-1.5:9b` - otherwise the adapter work is
silently replaced by the base weights. `ollama-local-models` in
`services/ollama.nix` runs as the unprivileged `ollama` user, hardlinks the
canonical GGUF into `/speed-storage/ollama/local` (inside the daemon's writable
`modelsDir`; the source inode must be owned by `ollama` so `ollama create` can
`chtimes` it), imports the base tag if missing, and symlinks its
content-addressed blob to that hardlink (excluded from `loadModels` because it is
not registry-pullable); the profile above becomes just a params layer over it.

## 8. Evaluation

Write the eval set **before** the first run:

- Held-out Nix tasks: write a module from a spec, fix a broken config, explain
  an assertion error, port a config fragment. Score by (a) `nix-instantiate`
  parse/eval success, (b) structural diff against `goldens/*.json` reference
  configs, (c) manual review.
- Regression: a small general-chat set to detect forgetting; compare against
  the base model with identical sampling.
- Fleet-conventions set: topology JSON edits, mayo API imports, secrix
  patterns - the things `AGENTS.md` teaches.

Report per-task pass/fail for base vs adapter, plus tokens/sec on the same
hardware so quality gains are not paid for by a 5x slowdown.

## 9. Risks

- **Secret leakage**: the session DBs contain a `credential` table and real
  conversations. Extract only message tables, run gitleaks, and never train on
  anything containing keys, tokens, or secrix plaintext.
- **Licensing**: fleet content is proprietary; nixpkgs is MIT. Record the
  licence and provenance of every dataset component.
- **Forgetting**: 2 epochs at r=16 on a narrow corpus is low-risk; keep the
  general-chat regression set.
- **GPU contention**: training evicts resident models; schedule accordingly.
- **Storage**: merged F16 GGUF (~18 GB) + checkpoints - keep on
  `/speed-storage`, never on LINDA's tmpfs root.

## 10. Decisions (2026-12-22)

| Decision | Ruling |
|---|---|
| Dataset scope | **Nix language only** - general Nix competence; fleet conventions stay in AGENTS.md context |
| Sequence budget | **2048** for the first run; raise only after measuring VRAM |
| Deployment eval gate | **Parse only** - generated Nix must pass `nix-instantiate`; golden diff and manual review remain optional diagnostics |
| Fleet default | **Keep `linda-ornith15-9b-cpu-64k`** - the fine-tuned lane runs as an experimental profile until eval proves it |
| Windowing policy | **Drop** examples over the 2048-token budget - most important Nix code is small; full splits archived to `dataset/full/` and dropped examples retained in `dataset/over-budget.jsonl` for a future sliding-window pass |

## 11. Implementation status (2026-12-27)

The training environment and first QLoRA run are now implemented in
`/speed-storage/bargman-tech/nix-training`.

### Environment

- `flake.nix` exposes `.#devShells.x86_64-linux.training` and the
  `.#apps.x86_64-linux.train-qlora` / `.#apps.x86_64-linux.check-cuda` apps.
  `pythonTrain` is defined once and shared by the app and devShell.
- Unsloth and unsloth-zoo need a **build-only** sandbox workaround: their
  `pythonImportsCheckPhase` imports the package while the Nix sandbox exposes
  `/proc/driver/nvidia/version` but hides `/dev/nvidia*`, causing
  `unsloth_zoo.device_type` to raise `NotImplementedError`. `flake.nix`
  overrides both packages via `pythonPackagesExtensions` with
  `UNSLOTH_ZOO_DISABLE_GPU_INIT=1` and `UNSLOTH_ALLOW_CPU=1` in `env`; these are
  build attributes only and are not baked into runtime. The invalid `__env__`
  attribute hack was removed.
- `ps.gguf` is included in `pythonTrain`, and `LLAMA_CPP_CONVERT` points at
  `${pkgsCuda.llama-cpp.src}/convert_hf_to_gguf.py`; that script has
  `Qwen3_5ForConditionalGeneration` conversion support in
  `conversion/qwen3vl.py`. Both the converter and `llama-quantize` were
  smoke-tested (`--help`).
- On LINDA the local nix daemon does not advertise the `cuda` system feature.
  Build/run CUDA outputs locally with:
  ```bash
  nix develop .#training --option builders '' --option system-features cuda
  ```
- `nix run .#check-cuda` validates `/dev/nvidia0`, the driver proc entry,
  `torch.cuda.is_available()`, bitsandbytes import, and an actual CUDA tensor
  operation. Verified on LINDA: torch 2.15.0 built against CUDA 13.5,
  RTX 3060 capability (8, 6), bitsandbytes 0.49.2.

### QLoRA script (`scripts/train-qlora.py`)

- Loads the composite checkpoint with `Qwen3_5ForConditionalGeneration`,
  drops `model.visual` for text-only training, and keeps LoRA off visual
  weights.
- Uses a custom bf16 QLoRA preparation that freezes the base and upcasts only
  1-D parameters. PEFT's generic `prepare_model_for_kbit_training` would cast
  the ~2.04B embedding/`lm_head` parameters to fp32 (~8 GiB) and exhaust the
  12 GiB RTX 3060.
- LoRA `r=16`, `alpha=16`, dropout 0 on all full-attention Q/K/V/O, all 24
  linear-attention/GatedDeltaNet projections (`in_proj_qkv`, `in_proj_z`,
  `in_proj_a`, `in_proj_b`, `out_proj`), and MLP (`gate_proj`, `up_proj`,
  `down_proj`). Trainable parameters: 43,278,336 (0.4810%).
- Masks non-assistant tokens to `-100` using rendered-text char offsets and
  token offset mappings (the bundled `chat_template.jinja` has no
  `{% generation %}` markers, so `return_assistant_tokens_mask=True` is not
  usable).
- Uses a custom right-padding collator (multiple of 8; labels padded with
  `-100`, attention mask with 0). In this environment `tokenizer.pad` /
  `DataCollatorForSeq2Seq` rejects the plain dict batches produced by the
  dataset mapper.
- Keeps the untied `lm_head` in bf16. Do **not** 4-bit quantize it:
  bitsandbytes `MatMul4Bit` dequantizes the full ~2 GiB weight on every forward
  and OOMs; CPU quantization of the 1B-parameter lm_head also takes ~11 min.
- Uses a custom text-only inner forward for training/eval: runs the text
  backbone via `inner.model(...)`, selects only hidden states whose next-token
  label is not `-100`, and computes `lm_head` + fp32 cross-entropy in
  checkpointed 64-token chunks. This produces the exact causal-LM loss without
  materializing a full `[S, 248320]` logits tensor (~1 GiB bf16 / ~2 GiB
  fp32). Returns a loss-only `CausalLMOutputWithPast` so Accelerate does not
  upcast logits to fp32.
- Sets `remove_unused_columns=False` (required because the wrapped inner
  forward has `*args, **kwargs`) and `prediction_loss_only=True`.
- Saves/evaluates every 200 steps (`save_total_limit=3`), supports `--resume`,
  uses paged AdamW 8-bit, bf16, gradient checkpointing (`use_reentrant=False`),
  `use_cache=False`, and refuses silent truncation (`--seq` is enforced).
- Verified exact-token dataset counts: train 2,637 / val 407 / test 197
  (3,241), no row over 2048 tokens.

### First run

- Longest-train-example smoke (2,045 tokens) succeeded on LINDA: 43,278,336
  trainable params, train loss 0.03561, ~9.3 s for the step, adapter saved;
  temporary outputs removed.
- Eval/save smoke (`--max-steps 2 --grad-accum 2 --eval-steps 1
  --save-steps 1`) succeeded: eval loss logged at each step and checkpoints
  plus final adapter saved.
- Full run launched detached in tmux session `nix-qlora-r16`:
  ```bash
  cd /speed-storage/bargman-tech/nix-training
  tmux new-session -d -s nix-qlora-r16 -c /speed-storage/bargman-tech/nix-training \
    'bash work/run-nix-qlora.sh'
  ```
- Output/adapter: `work/nix-qlora-r16`; log: `work/nix-qlora-r16/train.log`;
  exit code: `work/nix-qlora-r16/exit-code`.
- Hyperparameters: `--base .hf/ornith-1.5-9b-hf --train dataset/train.jsonl
  --val dataset/val.jsonl --r 16 --alpha 16 --seq 2048 --batch 1
  --grad-accum 8 --lr 2e-4 --epochs 2`.
- Monitor with:
  ```bash
  tmux attach -t nix-qlora-r16
  tail -f /speed-storage/bargman-tech/nix-training/work/nix-qlora-r16/train.log
  ```
- Training uses the RTX 3060 and may evict GPU-resident Ollama models; all
  checkpoints stay under `/speed-storage`.

#### Paused state (2026-12-27)

- The run was intentionally stopped to unload the GPU. At
  `2026-12-27T16:25:03+00:00` `kill -INT 1391941` sent SIGINT to
  `train-qlora.py`; it exited with `KeyboardInterrupt` and the pipeline wrote
  `exit-code=130`. The log reached ~step 214/660. The detached tmux session
  `nix-qlora-r16` was then killed, and `nvidia-smi` showed no training compute
  process (only baseline/display usage, ~1.7–2.3 GiB reported).
- The latest complete resume point is
  `work/nix-qlora-r16/checkpoint-200`:
  - `trainer_state.json`: `global_step=200`, `epoch=0.60675`,
    `max_steps=660`, `eval_loss=0.364945`.
  - Contains `adapter_config.json`, `adapter_model.safetensors` (~166 MiB),
    `optimizer.pt`, `scheduler.pt`, `rng_state.pth`, `trainer_state.json`, and
    `training_args.bin`.
  - Steps 201 through the interrupt at ~214 were not checkpointed and will be
    repeated on resume.
- Stop/unload commands used (use the bracketed `pgrep` pattern so it does not
  match the invoking shell; replace `1391941` with the current PID):
  ```bash
  cd /speed-storage/bargman-tech/nix-training
  tmux list-sessions
  pgrep -af '[t]rain-qlora.py'
  nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader
  kill -INT 1391941
  # Wait ~30 s; escalation order if needed:
  # kill -TERM 1391941
  # kill -KILL 1391941
  cat work/nix-qlora-r16/exit-code
  tmux kill-session -t nix-qlora-r16
  nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader
  ```
  Do **not** use `kill -STOP` to free the GPU: a stopped process retains its
  CUDA allocation (~9.7 GiB during this run). To actually unload the GPU,
  terminate the process and resume from the last checkpoint. Stopping during a
  checkpoint write can leave that checkpoint incomplete; here
  `checkpoint-200` was already complete before the SIGINT.

#### Resumed run (2026-12-28)

- Training was resumed on `2026-12-28T01:33:55+00:00` in a new detached tmux
  session `nix-qlora-r16` from
  `/speed-storage/bargman-tech/nix-training/work/nix-qlora-r16/checkpoint-200`.
- Command used:
  ```bash
  tmux new-session -d -s nix-qlora-r16 -c /speed-storage/bargman-tech/nix-training \
    'bash work/run-nix-qlora.sh /speed-storage/bargman-tech/nix-training/work/nix-qlora-r16/checkpoint-200'
  ```
- Active trainer PID: `4013071`; log:
  `work/nix-qlora-r16/train-resume-checkpoint-200.log`; exit code is written to
  `work/nix-qlora-r16/exit-code` on exit (currently still the prior `130`
  from the intentional pause).
- Verified progress resumed at step 201/660 (steps 201+ are recomputed because
  the prior stop at ~214 had no checkpoint after 200). GPU showed ~9.9 GiB used
  and 100% utilization. Next checkpoints/evals are at steps 400 and 600.

#### Resume from checkpoint

Use this procedure if the current run is interrupted again. Pick the newest
complete checkpoint (initially `checkpoint-200`, later `checkpoint-400` etc.)
and rename the checkpoint argument/log accordingly.

1. Verify the checkpoint is complete (`adapter_model.safetensors` and
   `trainer_state.json` present):
   ```bash
   cd /speed-storage/bargman-tech/nix-training
   ls -lh work/nix-qlora-r16/checkpoint-200
   ```
2. `work/run-nix-qlora.sh` accepts an optional checkpoint path and resumes
   with the same hyperparameters. Start it detached in tmux:
   ```bash
   tmux new-session -d -s nix-qlora-r16 -c /speed-storage/bargman-tech/nix-training \
     'bash work/run-nix-qlora.sh /speed-storage/bargman-tech/nix-training/work/nix-qlora-r16/checkpoint-200'
   ```
   The resumed run appends to
   `work/nix-qlora-r16/train-resume-checkpoint-200.log` and writes the final
   exit code to `work/nix-qlora-r16/exit-code` when it exits. (The current
   `exit-code` value `130` is from the intentional stop, not a failure.)
3. Equivalent direct command without the launcher:
   ```bash
   nix run .#train-qlora --option builders '' --option system-features cuda -- \
     --base .hf/ornith-1.5-9b-hf \
     --train dataset/train.jsonl \
     --val dataset/val.jsonl \
     --out work/nix-qlora-r16 \
     --r 16 --alpha 16 --seq 2048 --batch 1 \
     --grad-accum 8 --lr 2e-4 --epochs 2 \
     --resume work/nix-qlora-r16/checkpoint-200
   ```
4. Monitor after resume:
   ```bash
   tmux list-sessions
   tmux attach -t nix-qlora-r16
   tail -f /speed-storage/bargman-tech/nix-training/work/nix-qlora-r16/train-resume-checkpoint-200.log
   nvidia-smi --query-gpu=memory.used,memory.free,utilization.gpu --format=csv
   ```
   Next scheduled checkpoints/evals are at steps 400 and 600; the run ends at
   step 660. `run-nix-qlora.sh` leaves an interactive shell in the tmux pane
   after completion; use `tmux kill-session -t nix-qlora-r16` to close it.

#### Training completion, export, deploy, and smoke test (2026-12-28/29)

- QLoRA finished 660/660 steps with `exit-code` `0`: final `train_loss` 0.331,
  `eval_loss` 0.3525 (epoch 2); adapter saved to `work/nix-qlora-r16`.
- Adapter merged and exported to Q4_K_M GGUF at
  `/speed-storage/bargman-tech/nix-training/work/gguf/ornith15-9b-nix-q4_k_m.gguf`
  (sha256 `13726114a7de13e4433ca0821268ce156454a0fbbc28186824aa79372afe0597`,
  5.3 GiB). Imported into LINDA Ollama as base tag
  `linda-ornith15-9b-nix-q4` via `ollama-local-models` (non-root `ollama`
  hardlink in `/speed-storage/ollama/local`, blob symlinked to it).
- Deployed profile is `linda-ornith15-9b-nix-128k` (`num_ctx 131072`,
  `num_gpu 33`, `num_thread 38`, `maxOutputTokens 4096`, same sampling as the
  GPU-pinned base profile). Live `/api/ps` on LINDA (2026-12-29) showed the
  model resident with `context_length: 131072` and `size_vram: 8062878350`
  bytes (GPU-pinned full offload); fleet default remains
  `linda-ornith15-9b-cpu-64k`.
- **Manual user smoke test: PASS (2026-12-29)** as an interactive session
  shell.
- **Held-out repair eval (2026-12-30)**: 10 length-stratified
  `dataset/test.jsonl` repair prompts × 3 trials, identical sampling, thinking
  off, GPU-pinned 128K lanes. Adapter `linda-ornith15-9b-nix-128k` 30/30 parse
  and 30/30 exact AST vs original. Unadulterated `linda-ornith15-9b-gpu-128k`
  9/30 parse and 6/30 exact AST. Adapter is slower per token (44.7 vs 54.4
  tok/s) but faster wall-clock because it emits the fix instead of an
  explanation. This is the trained task on a 10-prompt slice; fleet default
  stays `linda-ornith15-9b-cpu-64k`. Script and rows:
  `nix-training/scripts/eval-repair.py`,
  `nix-training/work/eval-repair/`.
