# LINDA local-inference fleet.
#
# One ship: reflex and reader run against all six LINDA routes (ornith 64K
# CPU hot, ornith 256K q4, ornith 256K bf16, ornith 128K GPU-pinned, qwen4
# 128K and inkling 128K for MoE hybrid-offload comparison); the editor runs
# against the five large/GPU routes - the 64K hot route is for short
# interactions only.
# The harness's built-in build/plan agents stay the orchestration surface;
# these seventeen are subagents used for timing each model on each operation.
#
# Model routes come from services/litellm-backends.nix (LINDA entries), which
# shares its catalogue with services/ollama.nix.
#
# Theming is disabled for this fleet (services.opencode-fleet.theme = null),
# so display names are the skeleton IDs: reflex-ornith, reader-ornith256,
# editor-ornith-bf16, ...
{ generators, lib }:
let
  inherit (generators) mkAgent;

  # Same catalogue as services/ollama.nix and services/litellm-backends.nix.
  # Routes are always litellm/<backend>/<tag>, so a context retune renames the
  # tag here too instead of leaving a dead route behind.
  profiles = import ../../services/linda-ollama-models.nix;
  mkRoute = backend: "litellm/${backend}/${profiles.${backend}.tag}";

  ship = "USS-LINDA";

  # Agent-name labels: model key -> suffix used in the agent name.
  modelLabels = { ornithBf16 = "ornith-bf16"; ornithGpu = "ornith-gpu"; };

  models = {
    ornith = "linda-ornith15-9b";
    ornith256 = "linda-ornith15-9b-256k";
    ornithBf16 = "linda-ornith9-bf16-256k";
    ornithGpu = "linda-ornith15-9b-gpu-128k";
    qwen4 = "linda-qwen4-35b";
    inkling = "linda-inkling2-mini";
  };

  # Short per-agent system prompt: it replaces the harness base prompt, so it
  # must carry everything the agent needs.
  mkPrompt = o: name: ''
    You are ${name}, a ${o.role} agent in the LINDA local-inference fleet.
    ${o.brief}
    This system is declarative Nix: observe freely, but change it only through Nix, never by editing live state.
    Acquire tools with `nix-shell -p` or the `nix develop` shell where possible, and always read a project's flake.nix if it has one.
    Use absolute paths. Be concise and state uncertainty instead of guessing.
  '';

  # The permission map is the whole tool policy: wildcard deny first, then
  # explicit allows. Denying an MCP tool also drops its server's instruction
  # block and unavailable skills from the system prompt.
  ops = [
    {
      id = "reflex";
      role = "reflex";
      brief = "You have no tools. Answer briefly from the conversation alone; never claim to have run commands or read files. If the task needs tools, say so and stop.";
      models = [ "ornith" "ornith256" "ornithBf16" "ornithGpu" "qwen4" "inkling" ];
      permission = { "*" = "deny"; read = "deny"; };
      options = { reasoningEffort = "none"; };
      temperature = 0.2;
    }
    {
      id = "reader";
      role = "researcher";
      brief = "You are read-only: use read, grep and glob to inspect files, never modify anything. Cite absolute paths and line numbers.";
      models = [ "ornith" "ornith256" "ornithBf16" "ornithGpu" "qwen4" "inkling" ];
      permission = { "*" = "deny"; read = "allow"; grep = "allow"; glob = "allow"; };
      options = { reasoningEffort = "none"; };
      temperature = 0.3;
    }
    {
      id = "editor";
      role = "engineer";
      brief = "You may read, search, edit, write and run shell commands. Read a file before changing it, keep changes minimal, verify them, and report what changed.";
      models = [ "ornithBf16" "ornith256" "ornithGpu" "qwen4" "inkling" ];
      labels = { ornith256 = "ornith"; };
      permission = {
        "*" = "deny";
        bash = "allow";
        read = "allow";
        edit = "allow";
        write = "allow";
        grep = "allow";
        glob = "allow";
      };
      # Testing baseline: no thinking on any operation.
      options = { reasoningEffort = "none"; };
      temperature = 0.2;
    }
  ];

  agents = lib.concatMap
    (o: map
      (modelId:
        let
          name = "${o.id}-${(modelLabels // (o.labels or { })).${modelId} or modelId}";
        in
        mkAgent {
          inherit name;
          provider = "litellm";
          model = mkRoute models.${modelId};
          model-lock = [ profiles.${models.${modelId}}.tag ];
          inherit (o) role permission options temperature;
          prompt = mkPrompt o name;
          inherit ship;
          # Inline the running essentials instead of the 20 KB directives file.
          minimal = true;
        })
      o.models)
    ops;
in
{
  ships.linda = {
    computer = lib.elemAt agents 0;
    crewman = lib.elemAt agents 1;
    drones = lib.drop 2 agents;
  };
}
