# machines/LINDA/beats.nix — the beat DNA.
#
# One record per stream: { rhythm, flow, artifact } — everything else
# (session, unit name, wrapper paths, contract numbers) is derived at the
# wiring site. Rhythm is systemd's; flow is LLM-CORE's flow DSL
# (heartbeat-flow.nix); artifact is the filesystem contract the compacting
# session operates over. Nix replicates this file; runtime adaptation lives
# in the artifacts the briefs read, never here.
#
# Two streams today:
#   heartbeat — fires via services.opencode-fleet.heartbeat (the LLM-CORE
#               module schedules exactly one flow)
#   feedback  — a slower observer of heartbeat's write-time proof; fires via
#               the repo-local beat-feedback unit in default.nix. Extra
#               beats stay repo-local until the module grows a
#               beats.<name> option.
{ root ? "/speed-storage/beats" }:
{
  heartbeat = {
    interval = "0/2:00:00"; # even hours: 00, 02, 04, ...
    flow = "heartbeat";
    session = "LINDA_Heartbeat"; # module default: ${hostname}_Heartbeat
    artifact = "/speed-storage/heartbeat.timestamp";
    # Wired through services.opencode-fleet.heartbeat.* in default.nix.
  };

  feedback = {
    interval = "1/6:00:00"; # odd hours: 01, 07, 13, 19 — observes
    # ~1h after a heartbeat tick and never
    # collides with one (drift ~3600s); a
    # missed 00:00 tick shows at 01:00 as
    # drift 10800 > 7200+1800 -> status=late.
    flow = "feedback";
    session = "LINDA_Feedback"; # own session = own compaction loop
    # Seat and compact live in the flow (heartbeat-flow.nix), not here.
    # Same route the roster seats for this agent; passed on every run
    # because a model saved on the session overrides the agent file.
    model = "litellm/linda-ornith15-9b-cpu-64k/linda-ornith15-9b-cpu-64k";
    artifact = "${root}/feedback/observations.jsonl";
    report = "${root}/feedback/report.md";
    # The contract heartbeat promised (its interval), so feedback judges
    # against a build-time constant instead of a guess. Must track
    # heartbeat.interval above.
    expecting = { every = 7200; slack = 1800; };
  };
}
