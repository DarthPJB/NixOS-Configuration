# LINDA local-inference fleet.
#
# One ship, a 3x3 matrix: { reflex, reader, editor } x { qwen4, ornith, inkling }.
# The harness's built-in build/plan agents stay the orchestration surface; these
# nine are subagents used for timing each model on each operation.
#
# Model routes come from services/litellm-backends.nix (LINDA entries), which
# shares its catalogue with services/ollama.nix.
#
# The shared star-trek theme names agents by role and fleet order:
#   researchers (reflex/reader): Spock, Seven, Jadzia, Emony, Saru, Tuvok
#   engineers   (editor):        Geordi, B'Elanna, Scotty
# in the order reflex-qwen4, reader-qwen4, reflex-ornith, reader-ornith,
# reflex-inkling, reader-inkling, editor-qwen4, editor-ornith, editor-inkling.
{ generators, lib }:
let
  inherit (generators) mkAgent;

  ship = "USS-LINDA";

  models = [
    { id = "qwen4"; route = "litellm/linda-qwen4-35b/linda-qwen4-35b-a3b-128k"; }
    { id = "ornith"; route = "litellm/linda-ornith15-9b/linda-ornith15-9b-32k"; }
    { id = "inkling"; route = "litellm/linda-inkling2-mini/linda-inkling2-mini-128k"; }
  ];

  # The permission map is the whole tool policy: wildcard deny first, then
  # explicit allows. Denying an MCP tool also drops its server's instruction
  # block and unavailable skills from the system prompt.
  ops = [
    {
      id = "reflex";
      role = "researcher";
      permission = { "*" = "deny"; read = "deny"; };
    }
    {
      id = "reader";
      role = "researcher";
      permission = { "*" = "deny"; read = "allow"; grep = "allow"; glob = "allow"; };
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
    }
  ];

  agents = lib.concatMap
    (m: map
      (o: mkAgent {
        name = "${o.id}-${m.id}";
        provider = "litellm";
        model = m.route;
        model-lock = [ m.id ];
        inherit (o) role permission;
        inherit ship;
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
