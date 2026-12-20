# LINDA local-inference fleet.
#
# One ship, a 3x3 matrix: { reflex, reader, editor } x { qwen4, ornith, inkling }.
# The harness's built-in build/plan agents stay the orchestration surface; these
# nine are subagents used for timing each model on each operation.
#
# Model routes come from services/litellm-backends.nix (LINDA entries), which
# shares its catalogue with services/ollama.nix.
#
# Theming is disabled for this fleet (services.opencode-fleet.theme = null),
# so display names are the skeleton IDs: reflex-qwen4, reader-ornith,
# editor-inkling, ...
{ generators, lib }:
let
  inherit (generators) mkAgent;

  # Same catalogue as services/ollama.nix and services/litellm-backends.nix.
  # Routes are always litellm/<backend>/<tag>, so a context retune renames the
  # tag here too instead of leaving a dead route behind.
  profiles = import ../../services/linda-ollama-models.nix;
  mkRoute = backend: "litellm/${backend}/${profiles.${backend}.tag}";

  ship = "USS-LINDA";

  models = [
    { id = "qwen4"; route = mkRoute "linda-qwen4-35b"; }
    { id = "ornith"; route = mkRoute "linda-ornith15-9b"; }
    { id = "inkling"; route = mkRoute "linda-inkling2-mini"; }
  ];

  # The permission map is the whole tool policy: wildcard deny first, then
  # explicit allows. Denying an MCP tool also drops its server's instruction
  # block and unavailable skills from the system prompt.
  ops = [
    {
      id = "reflex";
      role = "reflex";
      permission = { "*" = "deny"; read = "deny"; };
      options = { reasoningEffort = "none"; };
    }
    {
      id = "reader";
      role = "researcher";
      permission = { "*" = "deny"; read = "allow"; grep = "allow"; glob = "allow"; };
      options = { reasoningEffort = "none"; };
    }
    {
      id = "editor";
      role = "engineer";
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
    }
  ];

  agents = lib.concatMap
    (m: map
      (o: mkAgent {
        name = "${o.id}-${m.id}";
        provider = "litellm";
        model = m.route;
        model-lock = [ m.id ];
        inherit (o) role permission options;
        inherit ship;
        # Inline the running essentials instead of the 20 KB directives file.
        minimal = true;
      })
      ops)
    models;
in
{
  ships.linda = {
    computer = lib.elemAt agents 0;
    crewman = lib.elemAt agents 1;
    drones = lib.drop 2 agents;
  };
}
