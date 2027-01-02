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
#   daemon          which daemon serves it (linda-ollama-daemons.nix)
#   experimental    routed for testing, but no fleet agents are generated
#   generation      optional: true for fine-tuned generations, so the fitness
#                   catalogue selects them without guessing from the tag name
#   gguf            optional: the local base GGUF behind this profile's base tag
#                   { source = exported file; sha256 = content hash;
#                     path = optional staged path, default is the source
#                     basename under /speed-storage/ollama/local }
#                   services/ollama.nix derives localBaseModels from these, so
#                   the base tag, blob hash and profile cannot skew.
#
# Each daemon has its own scheduler and store, so the same base can be resident
# on CPU and GPU at once. Within one daemon, tags sharing a base share a runner:
# a request for one evicts the other. Only CPU profiles may be hot.
{
  # CPU lane (hot): stays resident in ollama-cpu while the same weights run in
  # ollama-cuda.
  linda-ornith15-9b-cpu-64k = {
    tag = "linda-ornith15-9b-cpu-64k";
    daemon = "cpu";
    base = "ornith-1.5:9b";
    numCtx = 65536;
    numThread = 38;
    maxOutputTokens = 8192;
    # CPU prefill of a 17K-token prompt alone takes about 300s.
    timeout = 900;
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
  # Fleet default remains the CPU lane until eval promotes one of them.
  linda-ornith15-9b-nix-A-128k = {
    tag = "linda-ornith15-9b-nix-A-128k";
    daemon = "cuda";
    base = "linda-ornith15-9b-nix-q4";
    gguf = {
      source = "/speed-storage/bargman-tech/nix-training/work/gguf/ornith15-9b-nix-q4_k_m.gguf";
      sha256 = "13726114a7de13e4433ca0821268ce156454a0fbbc28186824aa79372afe0597";
    };
    generation = true;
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
    daemon = "cuda";
    base = "linda-ornith15-9b-builders-r3";
    gguf = {
      source = "/speed-storage/bargman-tech/nix-training/work/variants/builders-r3/gguf/builders-r3-q4_k_m.gguf";
      sha256 = "677e0311e3ff972a1f25f90951a763d16b64846a90541df248a72bbd77c104d2";
    };
    generation = true;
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
    daemon = "cuda";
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
    daemon = "cuda";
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
    daemon = "cuda";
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
    daemon = "cuda";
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
    daemon = "cuda";
    base = "ornith-1.5:9b";
    numCtx = 131072;
    numThread = 38;
    maxOutputTokens = 4096;
    timeout = 300;
    supportsFunctionCalling = true;
    numGpu = 33;
    sampling = { temperature = 0.6; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 0.0; repeatPenalty = 1.0; };
  };
  # Experimental: ollama-vulkan is started by hand and stops ollama-cuda, so
  # this route only answers while an operator has Vulkan running.
  linda-ornith15-9b-vulkan-32k = {
    tag = "linda-ornith15-9b-vulkan-32k";
    daemon = "vulkan";
    experimental = true;
    base = "ornith-1.5:9b";
    numCtx = 32768;
    numThread = 38;
    maxOutputTokens = 4096;
    timeout = 900;
    supportsFunctionCalling = true;
    numGpu = -1;
    sampling = { temperature = 0.6; topP = 0.95; topK = 20; minP = 0.0; presencePenalty = 0.0; repeatPenalty = 1.0; };
  };
}
