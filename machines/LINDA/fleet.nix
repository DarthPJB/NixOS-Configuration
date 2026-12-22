# LINDA local-inference fleet.
#
# One ship: reflex and reader run against all four LINDA routes (ornith 64K
# CPU hot, ornith 256K q4 cold, ornith 256K bf16 cold, ornith 16K GPU-pinned
# cold); the editor (engineer) runs against the three large/GPU routes - the
# 64K hot route is for short interactions only.
# The harness's built-in build/plan agents stay the orchestration surface;
# these eleven are subagents used for timing each model on each operation.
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
    ornithGpu = "linda-ornith15-9b-gpu-16k";
  };

  # The permission map is the whole tool policy: wildcard deny first, then
  # explicit allows. Denying an MCP tool also drops its server's instruction
  # block and unavailable skills from the system prompt.
  ops = [
    {
      id = "reflex";
      role = "reflex";
      models = [ "ornith" "ornith256" "ornithBf16" "ornithGpu" ];
      permission = { "*" = "deny"; read = "deny"; };
      options = { reasoningEffort = "none"; };
      temperature = 0.2;
    }
    {
      id = "reader";
      role = "researcher";
      models = [ "ornith" "ornith256" "ornithBf16" "ornithGpu" ];
      permission = { "*" = "deny"; read = "allow"; grep = "allow"; glob = "allow"; };
      options = { reasoningEffort = "none"; };
      temperature = 0.3;
    }
    {
      id = "editor";
      role = "engineer";
      models = [ "ornithBf16" "ornith256" "ornithGpu" ];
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
      (modelId: mkAgent {
        name = "${o.id}-${(modelLabels // (o.labels or { })).${modelId} or modelId}";
        provider = "litellm";
        model = mkRoute models.${modelId};
        model-lock = [ profiles.${models.${modelId}}.tag ];
        inherit (o) role permission options temperature;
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
