# Single source of truth for LINDA's Ollama model profiles.
#
# Each profile materialises one created tag (`ollama create <tag> -f ...`)
# from a base model, and the LiteLLM gateway advertises it as <name>/<tag>.
#
#   tag             created Ollama tag (manifest over the base model's blobs)
#   base            upstream model the tag is created FROM
#   numCtx          total context budget = max input + max output
#   numThread       llama.cpp -t: CPU cores handed to the model at load
#   numGpu          llama.cpp GPU layers: 0 = CPU only, -1 = fit automatically
#   maxOutputTokens completion reserve advertised by the gateway
#   timeout         per-deployment request timeout in seconds
#   sampling        llama.cpp sampling parameters (Modelfile PARAMETER)
#   hot             keep pinned in memory while the Ollama service runs
#                   (keep_alive = -1); everything else is a cold model with
#                   the service's default keep_alive (1h), for night-shift or
#                   single tasks.
#
# Several profiles may share one `base` with different `numCtx`: tags are
# independent manifests over the same blobs and route separately, but Ollama
# keys runners by the weights blob, so two tags over the same GGUF can never be
# resident together - a request for one evicts the other. A `clone = true`
# profile is the exception: it has a byte-different copy of the weights, so it
# can stay resident alongside the original.
# Two are resident at most (OLLAMA_MAX_LOADED_MODELS = 2).
{
  # CPU lane (hot): a byte-different clone of the ornith-1.5 GGUF (manifest
  # copied with the model layer's digest swapped for a marker-appended copy).
  # Identical weights, separate blob, so it stays resident while the same
  # weights own the GPU/hybrid lane. `clone = true`: imported by
  # ollama-clone-profiles, not by the Modelfile loop.
  linda-ornith15-9b-cpu-64k = {
    tag = "linda-ornith15-9b-cpu-64k";
    base = "ornith-1.5:9b";
    clone = true;
    numCtx = 65536;
    numThread = 38;
    maxOutputTokens = 8192;
    timeout = 300;
    supportsFunctionCalling = true;
    hot = true;
    numGpu = 0;
    sampling = { temperature = 1.0; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 1.5; repeatPenalty = 1.0; };
  };
  # Experimental fine-tuned lane: nix-native QLoRA adapter merged into the
  # ornith-1.5 9B base, exported as Q4_K_M GGUF and imported as the persistent
  # base tag `linda-ornith15-9b-nix-q4` (see ollama-local-models in
  # services/ollama.nix). GPU-pinned full offload like
  # `linda-ornith15-9b-gpu-128k` (33 = 32 blocks + output layer; 128K total
  # context, q8_0 KV ~2 GiB). Cold/on-demand; not the fleet default, base
  # remains `linda-ornith15-9b-cpu-64k` until eval proves the adapter.
  # Generation A: the first merged QLoRA (sha256 13726114…). Generation B
  # is builders-r3 (sha256 677e0311…). Both are cold GPU-pinned 128k lanes.
  # Fleet default remains the CPU clone until eval promotes one of them.
  linda-ornith15-9b-nix-A-128k = {
    tag = "linda-ornith15-9b-nix-A-128k";
    base = "linda-ornith15-9b-nix-q4";
    numCtx = 131072;
    numThread = 38;
    maxOutputTokens = 4096;
    timeout = 300;
    supportsFunctionCalling = true;
    numGpu = 33;
    sampling = { temperature = 0.6; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 0.0; repeatPenalty = 1.0; };
  };
  linda-ornith15-9b-nix-B-128k = {
    tag = "linda-ornith15-9b-nix-B-128k";
    base = "linda-ornith15-9b-builders-r3";
    numCtx = 131072;
    numThread = 38;
    maxOutputTokens = 4096;
    timeout = 300;
    supportsFunctionCalling = true;
    numGpu = 33;
    sampling = { temperature = 0.6; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 0.0; repeatPenalty = 1.0; };
  };
  # Full native context (qwen35.context_length = 262144). Cold: ~15-25 GB
  # resident and tens of minutes of CPU prefill at long prompts.
  linda-ornith15-9b-256k = {
    tag = "linda-ornith15-9b-256k";
    base = "ornith-1.5:9b";
    numCtx = 262144;
    numThread = 38;
    maxOutputTokens = 8192;
    timeout = 7200;
    supportsFunctionCalling = true;
    numGpu = -1;
    sampling = { temperature = 1.0; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 1.5; repeatPenalty = 1.0; };
  };
  # 16-bit comparison profile: the older `ornith` family publishes a bf16 9B
  # (18 GB). Same 256K geometry so speed is comparable with the q4 256K tag.
  # Text-only (no vision projector), unlike ornith-1.5.
  linda-ornith9-bf16-256k = {
    tag = "linda-ornith9-bf16-256k";
    base = "ornith:9b-bf16";
    numCtx = 262144;
    numThread = 38;
    maxOutputTokens = 8192;
    timeout = 7200;
    supportsFunctionCalling = true;
    numGpu = -1;
    sampling = { temperature = 1.0; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 1.5; repeatPenalty = 1.0; };
  };
  # MoE hybrid-offload probes at 128K: sparse experts tolerate CPU placement,
  # so these test how much partial GPU offload buys versus dense ornith.
  linda-qwen4-35b = {
    tag = "linda-qwen4-35b-a3b-128k";
    base = "qwen4:35b-a3b";
    numCtx = 131072;
    numThread = 48;
    maxOutputTokens = 8192;
    timeout = 3600;
    supportsFunctionCalling = true;
    numGpu = -1;
  };
  linda-inkling2-mini = {
    tag = "linda-inkling2-mini-128k";
    base = "inkling-2-mini";
    numCtx = 131072;
    numThread = 48;
    maxOutputTokens = 8192;
    timeout = 1200;
    supportsFunctionCalling = true;
    numGpu = -1;
  };
  # GPU-pinned probe: full offload required (33 = 32 blocks + output
  # layer). If VRAM is insufficient the scheduler fails the load instead of
  # silently falling back to CPU. On demand (cold),  128K total context.
  # KV cache is q8_0 fleet-wide (services/ollama.nix), so 128K KV is ~2 GiB.
  linda-ornith15-9b-gpu-128k = {
    tag = "linda-ornith15-9b-gpu-128k";
    base = "ornith-1.5:9b";
    numCtx = 131072;
    numThread = 38;
    maxOutputTokens = 4096;
    timeout = 300;
    supportsFunctionCalling = true;
    numGpu = 33;
    sampling = { temperature = 0.6; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 0.0; repeatPenalty = 1.0; };
  };
}
