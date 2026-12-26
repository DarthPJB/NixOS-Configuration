# ornith15-9b adapter training

Reference document for fine-tuning `ornith-1.5:9b` (Qwen3.5-based, 9B, Q4_K_M in the
fleet) into a "nix native" model and deploying the result on LINDA.

Status: research/design. Nothing here is deployed. Companion docs:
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
PARAMETER num_ctx 65536
PARAMETER num_thread 38
PARAMETER num_gpu 0
EOF
ollama create linda-ornith15-9b-nix-64k -f Modelfile
```

Unsloth shortcut: `model.save_pretrained_gguf("gguf/out", tok, quantization_method="q4_k_m")`
does merge+convert+quantize in one call - but the base must be 16-bit for the merge
and the converter must know the qwen35 architecture (check llama.cpp support first;
`convert_hf_to_gguf.py` is the authority).

### Catalogue entry

Once the tag exists on LINDA, add it to `services/linda-ollama-models.nix` so
LiteLLM and the fleet matrix pick it up automatically:

```nix
  linda-ornith15-9b-nix-64k = {
    tag = "linda-ornith15-9b-nix-64k";
    base = "linda-ornith15-9b-nix-q4";   # imported GGUF wrapped as a base tag
    numCtx = 65536;
    numThread = 38;
    maxOutputTokens = 8192;
    timeout = 300;
    supportsFunctionCalling = true;
    numGpu = 0;
    sampling = { temperature = 0.6; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 0.0; repeatPenalty = 1.0; };
  };
```

Caution: `ollama-create-profiles` recreates every non-clone tag from a
Modelfile on each Ollama start. A fine-tuned model must be imported as a
**base** (the GGUF wrapped as `linda-ornith15-9b-nix-q4`), not recreated from a
Modelfile that points at `ornith-1.5:9b` - otherwise the adapter work is
silently replaced by the base weights. Register the imported base with the
model loader, and the profile above becomes just a params layer over it.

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
