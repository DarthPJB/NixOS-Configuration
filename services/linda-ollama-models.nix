# Single source of truth for LINDA's Ollama model profiles.
#
# Each profile materialises one created tag (`ollama create <tag> -f ...`)
# from a base model, and the LiteLLM gateway advertises it as <name>/<tag>.
#
#   tag             created Ollama tag (manifest over the base model's blobs)
#   base            upstream model the tag is created FROM
#   numCtx          total context budget = max input + max output
#   numThread       llama.cpp -t: CPU cores handed to the model at load
#   maxOutputTokens completion reserve advertised by the gateway
#   timeout         per-deployment request timeout in seconds
#   hot             keep pinned in memory while the Ollama service runs
#                   (keep_alive = -1); everything else is a cold model with
#                   the service's default keep_alive (1h), for night-shift or
#                   single tasks.
#
# Several profiles may share one `base` with different `numCtx`: tags are
# independent manifests over the same blobs, so short-context and
# long-context variants of one model coexist and route separately.
# Only one is resident at a time (OLLAMA_MAX_LOADED_MODELS = 1).
{
  linda-ornith15-9b = {
    tag = "linda-ornith15-9b-32k";
    base = "ornith-1.5:9b";
    numCtx = 32768;
    numThread = 38;
    maxOutputTokens = 8192;
    timeout = 300;
    supportsFunctionCalling = true;
    hot = true;
  };
  linda-qwen4-35b = {
    tag = "linda-qwen4-35b-a3b-64k";
    base = "qwen4:35b-a3b";
    numCtx = 65536;
    numThread = 48;
    maxOutputTokens = 8192;
    timeout = 3600;
    supportsFunctionCalling = true;
  };
  linda-inkling2-mini = {
    tag = "linda-inkling2-mini-64k";
    base = "inkling-2-mini";
    numCtx = 65536;
    numThread = 48;
    maxOutputTokens = 8192;
    timeout = 1200;
    supportsFunctionCalling = true;
  };
}
