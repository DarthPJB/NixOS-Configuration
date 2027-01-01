# machines/LINDA/heartbeat-flow.nix — LINDA's flow set.
#
# Two flows, both seated on LINDA's local LiteLLM lanes, both compacting
# their own persistent session:
#   heartbeat — fired by the LLM-CORE module (services.opencode-fleet.heartbeat)
#   feedback  — fired by the repo-local beat-feedback unit in default.nix
#               (rhythm and contract live in beats.nix; the brief is here)
#
# It replaces the built-in flow set for this host. LINDA's fleet seats none of
# the agents the built-in flows name, so those flows cannot validate here —
# which is why this host set `flows = { }` before. These are the flows that
# are actually LINDA's.
{ lib }:

{
  ships.linda = {
    flows = [
      {
        name = "heartbeat";
        description = "Periodic host heartbeat";
        input = "Run the heartbeat task";
        # Compact the persistent session after each heartbeat run.
        compact = true;
        capacity = { concurrency = 1; };
        leaves.tick = {
          seat = "editor-ornith15-9b-cpu-64k";
          brief = builtins.readFile ./heartbeat.md;
        };
        sequence = [ "tick" ];
      }

      {
        name = "feedback";
        description = "Slow observer of heartbeat write-time evidence";
        input = "Run the feedback task";
        # Feedback's own session compacts after each run, same as heartbeat.
        compact = true;
        capacity = { concurrency = 1; };
        leaves.observe = {
          # Read-only by permission (fleet.nix ops.reader: * deny,
          # read/grep/glob allow) — enforced on the opencode2 run path.
          # The flow's mode field would only bind a compiled runner, so it
          # is deliberately unset until execution goes through one.
          seat = "reader-ornith15-9b-cpu-64k";
          brief = builtins.readFile ./feedback.md;
        };
        sequence = [ "observe" ];
      }
    ];
    # Ship capacity is the SUM of the flow peaks (D-L): two flows of peak 1.
    capacity = { concurrency = 2; };
  };

  seats = { };
  defaultFlows = [ ];
  materializeSpecialists = false;
}
