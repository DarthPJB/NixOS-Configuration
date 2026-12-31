# LINDA local-inference fleet.
#
# Reflex, reader, and editor agents are generated from the LINDA LiteLLM
# catalogue (services/linda-ollama-models.nix, also imported by
# services/litellm-backends.nix). A new profile appears here with no second
# list to edit. The agent suffix is the tag with the `linda-` prefix removed
# and lowercased, so `linda-ornith15-9b-nix-A-128k` becomes
# `editor-ornith15-9b-nix-a-128k`. The route is `litellm/<backend>/<tag>`.
#
# The hot CPU lane is reflex and reader only. Editor also keeps the
# nvidia-qwen4 cloud route, which is not a LiteLLM tag.
# The harness's built-in build/plan agents stay the orchestration surface.
#
# Theming is disabled for this fleet (services.opencode-fleet.theme = null),
# so display names are the skeleton IDs.
{ generators, lib }:
let
  inherit (generators) mkAgent;

  profiles = lib.filterAttrs (_: p: !(p.experimental or false))
    (import ../../services/linda-ollama-models.nix);
  ship = "USS-LINDA";

  tagLabel = tag: lib.toLower (lib.removePrefix "linda-" tag);

  # Backend attr name and tag differ for qwen4 and inkling. The gateway
  # advertises <backend>/<tag>, which is what OpenCode sends after the
  # litellm/ provider prefix.
  localModels = lib.mapAttrs
    (name: p: {
      provider = "litellm";
      model = "litellm/${name}/${p.tag}";
      lock = [ p.tag ];
      label = tagLabel p.tag;
      hot = p.hot or false;
      # The hot CPU lane is reflex and reader only — it is kept for short
      # interactions, not for editing. The heartbeat is exactly that short
      # interaction (docs/heartbeat-summary-service.md in LLM-CORE), so this one
      # profile is the exception: it also grows an editor. No other hot profile
      # does, and the exception is named here rather than implied.
      ops =
        if name == "linda-ornith15-9b-cpu-64k" then [ "reflex" "reader" "editor" ]
        else if p.hot or false then [ "reflex" "reader" ]
        else [ "reflex" "reader" "editor" ];
    })
    profiles;

  models = localModels // {
    nvidia-qwen4 = {
      provider = "nvidia";
      model = "nvidia/qwen/qwen4-35b-a3b";
      lock = [ "qwen4-35b-a3b" ];
      label = "nvidia-qwen4";
      hot = false;
      ops = [ "editor" ];
    };
  };

  mkPrompt = o: name: ''
    You are ${name}, a ${o.role} agent in the LINDA local-inference fleet.
    ${o.brief}
    This system is declarative Nix: observe freely, but change it only through Nix, never by editing live state.
    Acquire tools with `nix-shell -p` or the `nix develop` shell where possible, and always read a project's flake.nix if it has one.
    Use absolute paths. Be concise and state uncertainty instead of guessing.
  '';

  ops = {
    reflex = {
      id = "reflex";
      role = "reflex";
      brief = "You have no tools. Answer briefly from the conversation alone; never claim to have run commands or read files. If the task needs tools, say so and stop.";
      permission = { "*" = "deny"; read = "deny"; };
      options = { reasoningEffort = "none"; };
    };
    reader = {
      id = "reader";
      role = "researcher";
      brief = "You are read-only: use read, grep and glob to inspect files, never modify anything. Cite absolute paths and line numbers.";
      permission = { "*" = "deny"; read = "allow"; grep = "allow"; glob = "allow"; };
      options = { reasoningEffort = "none"; };
    };
    editor = {
      id = "editor";
      role = "engineer";
      brief = "You may read, search, edit, write and run shell commands. Read a file before changing it, keep changes minimal, verify them, and report what changed.";
      permission = {
        "*" = "deny";
        bash = "allow";
        read = "allow";
        edit = "allow";
        write = "allow";
        grep = "allow";
        glob = "allow";
      };
      options = { reasoningEffort = "none"; };
    };
  };

  pairsFor = op:
    lib.sort (a: b: a.name < b.name) (
      lib.mapAttrsToList
        (_: m: {
          inherit op;
          name = "${op.id}-${m.label}";
          model = m;
        })
        (lib.filterAttrs (_: m: builtins.elem op.id m.ops) models)
    );

  one = a: mkAgent {
    inherit (a) name;
    provider = a.model.provider;
    model = a.model.model;
    model-lock = a.model.lock;
    inherit (a.op) role permission options;
    prompt = mkPrompt a.op a.name;
    inherit ship;
    minimal = true;
  };

  reflex = pairsFor ops.reflex;
  hotReflex = lib.findFirst (a: a.model.hot) (builtins.head reflex) reflex;
  otherReflex = builtins.filter (a: a.name != hotReflex.name) reflex;
  # The fleet schema requires a computer and a crewman at the ship root.
  # Both are ordinary timing agents. The hot reflex stays the computer so
  # the short CPU route keeps a stable path.
  seated = [ hotReflex ] ++ otherReflex;
in
{
  ships.linda = {
    computer = one (builtins.head seated);
    crewman = one (builtins.elemAt seated 1);
    drones = map one (
      lib.drop 2 seated
      ++ pairsFor ops.reader
      ++ pairsFor ops.editor
    );
  };
}
