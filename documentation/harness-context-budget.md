# Harness Context Budget and Agent Profiles

**Status:** Living record - measured 2026-12-20, no configuration changed by this
document itself.
**Scope:** OpenCode harness request overhead (system prompt, tool schemas,
instructions, skills), agent-specific context reduction, and the minimum
framework per operation for realistic local inference.
**Evidence:** `/speed-storage/bargman-tech/NixOS-Configuration/raw-prompt.json`
(139,529 B captured request) and `raw-prompt-breakdown.md` (section accounting).
**Related:** [`linda-inference-on-demand.md`](linda-inference-on-demand.md),
`services/linda-ollama-models.nix`, `services/litellm-backends.nix`.

---

## 1. Method

A throwaway provider (`capture`) was pointed at a local recording HTTP server;
`opencode run -m capture/test "hi"` was executed and the outgoing request body
saved verbatim. No model inference was involved. Variants changed only the
agent definition and `--pure`:

- `build` agent, external plugins loaded (the deployed default)
- `build`, `--pure` (no external plugins)
- custom agent, `tools = { "*" = false; bash = true; read = true; }`
- same, `--pure`
- custom agent, `tools = { "*" = false; }`
- same plus `prompt = "You are CAPTURE-PROBE, a minimal agent."`

Measured on the deployed V1 harness (opencode 1.19.3), in a scratch directory
with no `AGENTS.md` in scope.

## 2. Measured results (V1)

| Agent configuration | Tools | Tool schemas | System message | Whole request |
|---|---:|---:|---:|---:|
| `build`, plugins loaded | 143 | 92,699 B | 45,957 B | 139,517 B |
| `build`, `--pure` | 132 | 85,482 B | 45,113 B | 131,437 B |
| `bash` + `read` only | 5 | 8,441 B | 9,688 B | 18,453 B |
| `bash` + `read` only, `--pure` | 5 | 8,441 B | 8,844 B | 17,601 B |
| no tools | 0 | 0 B | 9,688 B | 9,976 B |
| no tools + custom `prompt` | 0 | 0 B | 1,199 B | **1,380 B** |

The last row is ~99% smaller than the default: the user typed 2 bytes and the
default request was ~139.5 KB (~35K tokens at ~4 B/token).

Baseline composition (raw-prompt.json): system 45,957 B, user 2 B, 143 tool
schemas 92,699 B, model/stream options 110 B, JSON structure/wrappers 5,182 B.
Tool origins: github 29, prometheus 28, playwright 20, gitlab 9, filesystem 9,
nix-mcp 8, git 8, sqlite 6, time 2, plus built-in and goal tools.

## 3. Why denying tools shrinks the system message too

Tool schemas are not the only per-server cost. In the V2 source
(`/speed-storage/repo/opencode`):

- Tool snapshot is built from the merged agent/session permission ruleset -
  `packages/core/src/session/context.ts:132`.
- MCP instruction blocks are emitted only for servers where the agent may reach
  at least one tool - `packages/core/src/mcp/instructions.ts:86-99`.
- Skills are filtered per agent - `packages/core/src/skill/instructions.ts:74`;
  skills with `autoinvoke: false` are omitted from the list entirely (line 76).
- A non-empty agent `system` replaces the provider base prompt -
  `packages/core/src/session/model-request.ts:84-86`.

The measurements confirm the same behaviour in V1: denying all tools cut the
system message from 45,957 B to 9,688 B and the custom prompt cut it to 1,199 B.

Official docs (https://opencode.ai/docs/agents/): `system` "replaces the
provider's base prompt for that agent" while "project instructions, skills,
references, and other instruction sources are still added"; permissions are
ordered `action`/`resource`/`effect` rules with wildcards and last-match-wins;
subagents "run with fresh context in their own child sessions".

## 4. Minimum framework per operation

"Framework" = the smallest configuration that still does the job. Budgets are
for a fresh session; conversation adds on top.

| Tier | Operation | Tools | System prompt | Skills / MCP / AGENTS | Context | Suitable local model |
|---|---|---|---|---|---|---|
| 0 Reflex | classify, route, title, one-line transforms | none | short custom (< 500 tok) | none | 4-8K | 1-4B |
| 1 Chat | Q&A, drafting, short reasoning | none or `time` | short custom | none | 8-32K | 4-9B |
| 2 Reader | summarize, review, RAG over docs | `read`, `grep`, `glob` | short custom | no MCP; 0-1 skill | 32K | 7-9B |
| 3 Editor | single-file edits, small repo tasks | `read`, `grep`, `glob`, `edit`, `write`, `bash` | base or short custom | no MCP | 32K | 9B-35B MoE |
| 4 Engineer | multi-file agentic coding | tier 3 + `git`, `filesystem` (only if needed) | base | only the skills in use | 128K | 35B MoE |
| 5 Fleet | cross-service work, browser, monitoring | full set | base | all servers | 128K+ | large cloud model |

Rules of thumb:

- Tier 0-2 should never carry the MCP surface; a 32K route cannot afford it
  (the measured floor with the full surface is already ~36K tokens).
- Tier 3 is the realistic local workhorse: ~4.6K tokens of overhead instead of
  ~35K.
- Every MCP server is paid on every request of every session that can reach it;
  attach servers per agent (tier 4-5), not globally.
- A custom prompt replaces the base instructions: you then own all guidance,
  including tool-usage policy. Keep it accurate about the tools you allow.
- `--pure` drops plugin-contributed prompt text and tools (~600 B of goal policy
  and the plugin tools in the measured capture).

## 5. Local inference implications

- LINDA: heavy MoE (qwen4) at 128K for tier 4; warm small model at 32K for
  tier 0-2. One loaded model at a time; switching drops the prompt cache.
- pillar-of-autum: control plane plus 16 GB shared RAM - only tier 0-2 (3-4B,
  <=32K) is realistic; the 9B/12B at 128K/256K routes exceed the memory budget.
- A 32K route cannot host tier 4-5 sessions; the harness floor overflows before
  the first useful message and compaction loops.
- Compaction is a symptom, not a fix: at tier 0-3, restart the session instead
  of compacting; keep `compaction.keep.tokens` small and the buffer honest.

## 6. Open decisions

- Whether the fleet's default agent stays tier 5 or splits into per-role agent
  profiles (LLM-CORE `opencode-fleet`).
- Whether MCP servers move from global config to per-agent reachability.
- Whether the V2 codemode (`execute` collapsing MCP tools) becomes the default
  for tier 4.
- How much AGENTS.md to keep for local tiers, since it is session-level and not
  filtered by tool permissions.
