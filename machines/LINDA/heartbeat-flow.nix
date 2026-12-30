# machines/LINDA/heartbeat-flow.nix — LINDA's heartbeat flow.
#
# One leaf, seated on the cpu editor agent, its brief read from heartbeat.md.
# The timer that fires it lives in the LLM-CORE module
# (services.opencode-fleet.heartbeat); this file is only the flow.
#
# It replaces the built-in flow set for this host. LINDA's fleet seats none of
# the agents the built-in flows name, so those flows cannot validate here —
# which is why this host set `flows = { }` before. The heartbeat is the first
# flow that is actually LINDA's.
{ lib }:

{
  ships.linda = {
    flows = [
      {
        name = "heartbeat";
        description = "Periodic host heartbeat";
        input = "Run the heartbeat task";
        capacity = { concurrency = 1; };
        # Launch opencode2, not opencode. The runner is built against the
        # agent-functor pin that has an opencode2 backend; without this the
        # leaf would launch the V1 binary.
        backend = "opencode2";
        leaves.tick = {
          seat = "editor-ornith15-9b-cpu-64k";
          brief = builtins.readFile ./heartbeat.md;
        };
        sequence = [ "tick" ];
      }
    ];
    capacity = { concurrency = 1; };
  };

  seats = { };
  defaultFlows = [ ];
  materializeSpecialists = false;
}
