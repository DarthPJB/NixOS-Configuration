# Fleet LiteLLM backend catalogue.
#
# Shared by the alpha-three gateway (Gate 1 rollback) and the pillar-of-autum
# gateway (the fold-down control plane). The `pillarUrl` seam carries the
# co-located Ollama address (pillar binds the WG address, not loopback).
{ pillarUrl ? "http://10.88.127.110:11434/v1" }:
{
  # LINDA Ollama — one backend per created tag, same URL, honest metadata
  linda-ornith9 = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-ornith9-q4-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-ornith35 = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-ornith35-q4-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-laguna-xs = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-laguna-xs-q4-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-laguna-xs-bf16 = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-laguna-xs-bf16-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-laguna-s = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-laguna-s-q4-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-qwen38 = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-qwen38-27b-q4-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 3600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  # LINDA pillar comparison models — same num_ctx as pillar-of-autum for A/B testing
  linda-qwen3-4b-32k = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-qwen3-4b-32k" ];
    maxInputTokens = 32768;
    maxOutputTokens = 8192;
    timeout = 300;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-qwen35-9b-128k = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-qwen35-9b-128k" ];
    maxInputTokens = 131072;
    maxOutputTokens = 8192;
    timeout = 600;
    mode = "chat";
    supportsFunctionCalling = true;
  };
  linda-gemma4-12b-256k = {
    url = "http://10.88.127.88:11434/v1";
    modelType = "openai";
    apiKey = "none";
    models = [ "linda-gemma4-12b-256k" ];
    maxInputTokens = 262144;
    maxOutputTokens = 8192;
    timeout = 900;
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
