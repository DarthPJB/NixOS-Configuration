# Raw LLM request breakdown — `raw-prompt.json`

Reference analysis of the captured raw OpenAI-compatible chat-completions request
body at `raw-prompt.json` (139,529 bytes, single-line compact JSON).

## 1. What this file is and how it was captured

`raw-prompt.json` is the exact HTTP request body the harness sends for one turn:
keys `max_tokens`, `messages`, `model`, `stream`, `stream_options`, `tool_choice`,
`tools`. It contains two messages (one `system`, one `user`) and **143 tool schemas**.

Capture method: a throwaway provider was pointed at a local recording HTTP server,
a single trivial `hi` prompt was sent, and the request body was recorded verbatim.
**No model inference happened** — this is the outgoing request only, not a reply.

Caveat: this is a **fresh-session floor**, i.e. the baseline cost of a brand-new
session with the full tool/MCP surface attached. It is **not a specific historic
session**; a real conversation adds prior turns, tool results, and file content on
top of this floor. The capture ran in a scratch directory (`/tmp/opencode/oc-capture`,
workspace root `/`, no git repo), so no project `AGENTS.md` was injected into the
system message; in a project session that content would add further bytes.

## 2. Overall accounting

Token figures are **estimates** under the stated **~4 bytes/token** assumption
(English-heavy JSON and prose). They are not tokenizer output and will drift for
path- or punctuation-heavy text.

| Section | Bytes | Est. tokens (~4 B/token) | Share of payload |
|---|---:|---:|---:|
| System message content | 45,969 | ~11,500 | 34.2% |
| User message content (`hi`) | 2 | ~1 | ~0% |
| Tools (143 function schemas, compact JSON, summed) | 88,266 | ~22,100 | 65.7% |
| Other metadata (`model`, `max_tokens`, `stream`, `stream_options`, `tool_choice`) | 110 | ~30 | ~0% |
| JSON structure and string escaping (143 `{"type":"function",...}` wrappers, quotes/newlines escaped in the system string, top-level keys) | 5,182 | ~1,300 | 3.7% |
| **Whole file** | **139,529** | **~34,900** | 100% |

Notes on measurement: the system content is 45,969 UTF-8 bytes but 45,957
characters (12 bytes come from multibyte characters); `jq length` counts
characters, so byte counts here come from `wc -c` on the decoded string. The
tools array serialized in the request is 92,843 bytes; the 88,266 figure is the
sum of each `function` object serialized individually.

## 3. System message breakdown (45,969 bytes)

The system content splits into five regions, measured in bytes including their
line breaks:

| Region | Bytes | Share of system | Est. tokens (~4 B/token) |
|---|---:|---:|---:|
| opencode base instructions (from `You are opencode...` through `# Code References`) | 8,528 | 18.6% | ~2,100 |
| Model identity line + `<env>` block | 317 | 0.7% | ~80 |
| `<mcp_instructions>` block (one server: `prometheus`) | 19,413 | 42.2% | ~4,850 |
| Skills preamble + `<available_skills>` catalogue (20 skills) | 16,868 | 36.7% | ~4,200 |
| OpenCode goal mode policy | 844 | 1.8% | ~210 |

Base-instruction headings (titles only): `# Tone and style`, `# Proactiveness`,
`# Following conventions`, `# Code style`, `# Doing tasks`,
`# Tool usage policy`, `# Code References`.

The env block is small and factual:

```
<env>
  Working directory: /tmp/opencode/oc-capture
  Workspace root folder: /
  Is directory a git repo: no
  Platform: linux
  Today's date: Sun Dec 20 2026
</env>
```

**Largest contributors:** the Prometheus MCP instruction block (19,413 B, 42%)
and the skills catalogue (16,868 B, 37%) together are ~79% of the system
message; the base harness instructions are only 19%. Each connected MCP server
adds both a prose instruction block here and its tool schemas in `tools`.

## 4. Tool-schema breakdown (143 tools, 88,266 bytes summed)

Byte size is the compact JSON serialization of each `function` object
(name + description + parameter schema).

### 4.1 Grouped summary by origin

| Origin | Tools | Bytes | Est. tokens (~4 B/token) |
|---|---:|---:|---:|
| Built-in harness (`bash`, `task`, `todowrite`, `edit`, `read`, `webfetch`, `grep`, `glob`, `write`, `skill`, `read_mcp_resource`, `list_mcp_resources`, `list_mcp_resource_templates`) | 13 | 22,390 | ~5,600 |
| github | 29 | 17,003 | ~4,250 |
| prometheus | 28 | 10,897 | ~2,700 |
| nix-mcp | 8 | 8,623 | ~2,150 |
| playwright | 20 | 7,436 | ~1,860 |
| goal tools | 11 | 6,876 | ~1,720 |
| gitlab | 9 | 5,498 | ~1,370 |
| filesystem | 9 | 4,639 | ~1,160 |
| git | 8 | 2,376 | ~590 |
| sqlite | 6 | 1,485 | ~370 |
| time | 2 | 1,043 | ~260 |

The bare harness plus the 11 MCP servers account for all 143 schemas. The two
goal-tool families (`create/get/set/replace/update_goal*`, `stop/clear/list_all_goals`,
`get_goal_history`) are counted as one group.

### 4.2 Top 10 tools individually

| # | Tool | Bytes |
|---:|---|---:|
| 1 | `bash` | 5,244 |
| 2 | `task` | 4,385 |
| 3 | `todowrite` | 2,655 |
| 4 | `nix-mcp_nix_store_path_query` | 2,099 |
| 5 | `edit` | 1,927 |
| 6 | `nix-mcp_nix_search` | 1,897 |
| 7 | `read` | 1,703 |
| 8 | `webfetch` | 1,262 |
| 9 | `set_goal` | 1,224 |
| 10 | `create_goal` | 1,169 |

`bash` alone is ~6% of all tool bytes; its schema embeds a long prose description
(workflow rules, git guidance, truncation behaviour).

### 4.3 All 143 tools, sorted descending

| # | Tool | Bytes |
|---:|---|---:|
| 1 | `bash` | 5244 |
| 2 | `task` | 4385 |
| 3 | `todowrite` | 2655 |
| 4 | `nix-mcp_nix_store_path_query` | 2099 |
| 5 | `edit` | 1927 |
| 6 | `nix-mcp_nix_search` | 1897 |
| 7 | `read` | 1703 |
| 8 | `webfetch` | 1262 |
| 9 | `set_goal` | 1224 |
| 10 | `create_goal` | 1169 |
| 11 | `grep` | 1152 |
| 12 | `nix-mcp_nix_config` | 1133 |
| 13 | `glob` | 1083 |
| 14 | `github_create_pull_request_review` | 1072 |
| 15 | `nix-mcp_nix_eval` | 1061 |
| 16 | `write` | 995 |
| 17 | `update_goal` | 973 |
| 18 | `prometheus_label_values` | 973 |
| 19 | `replace_goal` | 961 |
| 20 | `prometheus_range_query` | 956 |
| 21 | `github_list_issues` | 938 |
| 22 | `prometheus_delete_series` | 915 |
| 23 | `nix-mcp_nix_derivation_info` | 901 |
| 24 | `prometheus_label_names` | 894 |
| 25 | `prometheus_exemplar_query` | 877 |
| 26 | `prometheus_series` | 862 |
| 27 | `github_list_pull_requests` | 839 |
| 28 | `github_update_issue` | 838 |
| 29 | `gitlab_create_merge_request` | 821 |
| 30 | `playwright_browser_type` | 817 |
| 31 | `github_push_files` | 811 |
| 32 | `github_search_issues` | 808 |
| 33 | `gitlab_push_files` | 804 |
| 34 | `github_list_code_scanning_alerts` | 796 |
| 35 | `playwright_browser_drag` | 775 |
| 36 | `gitlab_create_or_update_file` | 759 |
| 37 | `github_create_or_update_file` | 752 |
| 38 | `github_create_pull_request` | 723 |
| 39 | `gitlab_create_issue` | 707 |
| 40 | `github_create_issue` | 695 |
| 41 | `nix-mcp_nix_realize` | 688 |
| 42 | `time_convert_time` | 681 |
| 43 | `skill` | 645 |
| 44 | `playwright_browser_select_option` | 641 |
| 45 | `github_search_users` | 633 |
| 46 | `prometheus_query` | 630 |
| 47 | `github_merge_pull_request` | 617 |
| 48 | `filesystem_move_file` | 595 |
| 49 | `filesystem_search_files` | 593 |
| 50 | `github_search_code` | 588 |
| 51 | `filesystem_read_multiple_files` | 581 |
| 52 | `gitlab_create_repository` | 554 |
| 53 | `filesystem_create_directory` | 537 |
| 54 | `filesystem_list_directory` | 534 |
| 55 | `github_update_pull_request_branch` | 533 |
| 56 | `nix-mcp_nix_flake_resolve` | 529 |
| 57 | `filesystem_get_file_info` | 520 |
| 58 | `update_goal_objective` | 519 |
| 59 | `read_mcp_resource` | 517 |
| 60 | `gitlab_get_file_contents` | 511 |
| 61 | `github_get_file_contents` | 504 |
| 62 | `update_goal_status` | 497 |
| 63 | `github_list_commits` | 496 |
| 64 | `filesystem_write_file` | 487 |
| 65 | `filesystem_read_file` | 483 |
| 66 | `prometheus_targets_metadata` | 476 |
| 67 | `gitlab_create_branch` | 470 |
| 68 | `github_create_branch` | 470 |
| 69 | `github_create_repository` | 466 |
| 70 | `playwright_browser_click` | 463 |
| 71 | `playwright_browser_hover` | 462 |
| 72 | `github_get_code_scanning_alert` | 457 |
| 73 | `github_add_issue_comment` | 457 |
| 74 | `playwright_browser_take_screenshot` | 454 |
| 75 | `gitlab_search_repositories` | 452 |
| 76 | `git_git_create_branch` | 439 |
| 77 | `github_get_issue` | 431 |
| 78 | `list_mcp_resource_templates` | 427 |
| 79 | `gitlab_fork_repository` | 420 |
| 80 | `github_get_pull_request_status` | 420 |
| 81 | `prometheus_docs_search` | 415 |
| 82 | `github_fork_repository` | 408 |
| 83 | `github_get_pull_request_files` | 403 |
| 84 | `github_get_pull_request_comments` | 400 |
| 85 | `list_mcp_resources` | 395 |
| 86 | `github_get_pull_request_reviews` | 391 |
| 87 | `github_get_pull_request` | 388 |
| 88 | `playwright_browser_file_upload` | 384 |
| 89 | `prometheus_metric_metadata` | 377 |
| 90 | `github_search_repositories` | 374 |
| 91 | `time_get_current_time` | 362 |
| 92 | `list_all_goals` | 351 |
| 93 | `playwright_browser_press_key` | 349 |
| 94 | `prometheus_snapshot` | 347 |
| 95 | `stop_goal` | 338 |
| 96 | `prometheus_docs_read` | 330 |
| 97 | `clear_goal` | 326 |
| 98 | `git_git_add` | 319 |
| 99 | `playwright_browser_tab_new` | 318 |
| 100 | `nix-mcp_nix_store_info` | 315 |
| 101 | `filesystem_list_allowed_directories` | 309 |
| 102 | `playwright_browser_wait` | 303 |
| 103 | `playwright_browser_tab_close` | 303 |
| 104 | `git_git_commit` | 301 |
| 105 | `playwright_browser_tab_select` | 299 |
| 106 | `playwright_browser_install` | 295 |
| 107 | `github_get_me` | 295 |
| 108 | `git_git_log` | 291 |
| 109 | `git_git_diff_unstaged` | 287 |
| 110 | `get_goal` | 282 |
| 111 | `playwright_browser_navigate` | 281 |
| 112 | `sqlite_describe-table` | 274 |
| 113 | `sqlite_append-insight` | 272 |
| 114 | `sqlite_write-query` | 270 |
| 115 | `playwright_browser_snapshot` | 265 |
| 116 | `git_git_diff_staged` | 261 |
| 117 | `sqlite_read-query` | 256 |
| 118 | `sqlite_create-table` | 253 |
| 119 | `git_git_status` | 241 |
| 120 | `git_git_reset` | 237 |
| 121 | `get_goal_history` | 236 |
| 122 | `prometheus_ready` | 233 |
| 123 | `prometheus_reload` | 229 |
| 124 | `playwright_browser_navigate_forward` | 218 |
| 125 | `playwright_browser_navigate_back` | 216 |
| 126 | `prometheus_quit` | 205 |
| 127 | `prometheus_clean_tombstones` | 203 |
| 128 | `playwright_browser_tab_list` | 200 |
| 129 | `playwright_browser_pdf_save` | 199 |
| 130 | `playwright_browser_close` | 194 |
| 131 | `prometheus_healthy` | 190 |
| 132 | `prometheus_list_rules` | 178 |
| 133 | `prometheus_alertmanagers` | 177 |
| 134 | `prometheus_tsdb_stats` | 175 |
| 135 | `prometheus_docs_list` | 172 |
| 136 | `prometheus_list_targets` | 170 |
| 137 | `prometheus_wal_replay_status` | 161 |
| 138 | `prometheus_runtime_info` | 161 |
| 139 | `sqlite_list-tables` | 160 |
| 140 | `prometheus_build_info` | 157 |
| 141 | `prometheus_config` | 149 |
| 142 | `prometheus_list_alerts` | 148 |
| 143 | `prometheus_flags` | 137 |

## 5. Model and stream options

| Key | Value |
|---|---|
| `model` | `"test"` (provider identity in the capture: `capture/test`) |
| `stream` | `true` |
| `stream_options` | `{"include_usage": true}` |
| `tool_choice` | `"auto"` |
| `max_tokens` | `32000` |

`stream: true` with `include_usage` means the response is streamed and the final
chunk carries token-usage accounting. `tool_choice: "auto"` lets the model pick
any of the 143 tools; `max_tokens: 32000` caps only the *output*, not the input.

## 6. Consequences and interpretation

- **Per-request floor is ~35K estimated tokens** (~139.5 KB) before any real
  conversation. Every turn re-sends the system message and all 143 tool schemas,
  so this is paid on each request, not once per session.
- **Tool schemas dominate** (~22.1K of ~34.9K estimated tokens, ~66% of bytes),
  followed by the system message (~11.5K). The user's actual prompt is 2 bytes.
- **Small-context routes are effectively unusable.** On a 32K-token context
  route, the floor already exceeds the window before the user says anything, so
  the first request triggers immediate compaction/truncation (or outright
  rejection). Even a 64K route leaves under half its window for history and
  output.
- **MCP breadth is the main lever.** Each connected server adds both prose
  instructions and schemas: prometheus alone is 19,413 B of instructions plus
  10,897 B of schemas (~7.6K estimated tokens); github adds 17,003 B of schemas;
  playwright 7,436 B; gitlab 5,498 B; nix-mcp 8,623 B. Disconnecting servers or
  trimming tool sets is the most direct way to shrink the floor.
- **`max_tokens: 32000` interacts with the window:** prompt + reserved output
  must fit the model's context, so a route must be sized for roughly 35K input
  plus whatever output headroom is granted.
- Surfaces that dominate, in order: tools (harness `bash`/`task`/`todowrite`
  first), MCP instruction prose (prometheus), the skills catalogue, then the
  base system instructions.

## 7. Reproduction commands

Run from the repository root (read-only; `raw-prompt.json` untouched):

```bash
# File size, top-level shape and scalar options
ls -l raw-prompt.json
jq 'keys' raw-prompt.json
jq '{model, stream, stream_options, tool_choice, max_tokens}' raw-prompt.json

# Message sizes (jq length = characters)
jq '.messages | length, (.[] | {role, content_type: (.content|type), bytes: (.content|tostring|length)})' raw-prompt.json

# Byte-accurate sizes (wc -c on the decoded payload)
jq -j '.messages[0].content' raw-prompt.json | wc -c
jq -j '.messages[1].content' raw-prompt.json | wc -c
jq -c '.tools' raw-prompt.json | wc -c
jq -c '.messages' raw-prompt.json | wc -c

# System message split into sections (written to a scratch copy outside the repo)
mkdir -p /tmp/opencode/rawprompt
jq -r '.messages[0].content' raw-prompt.json > /tmp/opencode/rawprompt/system.txt
# section line ranges: base 1-95, env 96-105, mcp 106-368, skills 369-472, goal 473-480
for r in "1,95" "96,105" "106,368" "369,472" "473,480"; do
  printf '%s\t' "$r"; sed -n "${r}p" /tmp/opencode/rawprompt/system.txt | wc -c
done

# Per-tool sizes, sorted descending
jq -r '.tools[] | "\(.function|tostring|length)\t\(.function.name)"' raw-prompt.json \
  | sort -rn > /tmp/opencode/rawprompt/tools.tsv
awk -F'\t' '{s+=$1} END {print "TOTAL", s, "COUNT", NR}' /tmp/opencode/rawprompt/tools.tsv

# Grouped totals by origin prefix
awk -F'\t' '{ n=$2
  if (n ~ /^github_/) g="github"; else if (n ~ /^prometheus_/) g="prometheus"
  else if (n ~ /^playwright_/) g="playwright"; else if (n ~ /^gitlab_/) g="gitlab"
  else if (n ~ /^filesystem_/) g="filesystem"; else if (n ~ /^nix-mcp_/) g="nix-mcp"
  else if (n ~ /^git_/) g="git"; else if (n ~ /^sqlite_/) g="sqlite"
  else if (n ~ /^time_/) g="time"; else if (n ~ /_goal/) g="goal"; else g="harness"
  bytes[g]+=$1; cnt[g]++ }
  END { for (g in bytes) printf "%-12s %4d tools %7d bytes\n", g, cnt[g], bytes[g] }' \
  /tmp/opencode/rawprompt/tools.tsv | sort -k4 -rn
```
