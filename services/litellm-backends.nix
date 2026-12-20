# Fleet LiteLLM backend catalogue.
#
# Shared by the alpha-three gateway (Gate 1 rollback) and the pillar-of-autum
# gateway (the fold-down control plane). The `pillarUrl` seam carries the
# co-located Ollama address (pillar binds the WG address, not loopback).
{ pillarUrl ? "http://10.88.127.110:11434/v1" }:
{
  # LINDA Ollama — one backend per created tag.
  # Selection rationale: documentation/linda-inference-on-demand.md (2026-12-13).
  # Context contract (F-06): maxInputTokens + maxOutputTokens must equal the
  # tag's num_ctx in services/ollama.nix. Ollama's num_ctx is prompt PLUS
  # completion, so advertising the full context as input oversubscribes it.
  linda-ornith15-9b = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-ornith15-9b-32k" ];
    maxInputTokens = 24576;
    maxOutputTokens = 8192;
    timeout = 300;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-qwen4-35b = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-qwen4-35b-a3b-128k" ];
    maxInputTokens = 122880;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-inkling2-mini = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-inkling2-mini-128k" ];
    maxInputTokens = 122880;
    maxOutputTokens = 8192;
    timeout = 1200;
    mode = "chat";
    supportsFunctionCalling = true;
  };

  cluster-box-laguna-xs = {
    url = "http://10.88.127.211:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "laguna-xs-2.1:q4_K_M" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
  };
  cluster-box-ornith35 = {
    url = "http://10.88.127.211:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "ornith:35b" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
  };

  # pillar-of-autum — Intel Core Ultra 5 125H (16 GB RAM, CPU-only)
  pillar-qwen3b = {
    url = pillarUrl;
    modelType = "openai";
    apiKey = "none";
    models = [ "pillar-qwen3b" ];
    maxInputTokens = 32768;
    maxOutputTokens = 8192;
    timeout = 300;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  pillar-qwen7b = {
    url = pillarUrl;
    modelType = "openai";
    apiKey = "none";
    models = [ "pillar-qwen7b" ];
    maxInputTokens = 32768;
    maxOutputTokens = 8192;
    timeout = 600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  pillar-qwen3-4b-32k = {
    url = pillarUrl;
    modelType = "openai";
    apiKey = "none";
    models = [ "pillar-qwen3-4b-32k" ];
    maxInputTokens = 32768;
    maxOutputTokens = 8192;
    timeout = 300;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  pillar-qwen35-9b-128k = {
    url = pillarUrl;
    modelType = "openai";
    apiKey = "none";
    models = [ "pillar-qwen35-9b-128k" ];
    maxInputTokens = 131072;
    maxOutputTokens = 8192;
    timeout = 600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  pillar-gemma4-12b-256k = {
    url = pillarUrl;
    modelType = "openai";
    apiKey = "none";
    models = [ "pillar-gemma4-12b-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 900;
    mode = "chat";
    supportsFunctionCalling = true;
  };
}
