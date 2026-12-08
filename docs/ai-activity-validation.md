# AI Activity source validation

This document records how AI Activity will count Codex and Claude Code usage, how those rules were validated against real local history on 2026-12-08, and every discrepancy and limitation found. It depends on the local agent logs described below and on the independent reference counter in `tests/ai_reference/`, which later phases must match. No agent file was modified; destructive and edge-case tests use synthetic copies (`tests/ai_fixtures.py`).

## Sources

| Agent | Source | Use |
|---|---|---|
| Codex (CLI, Desktop, VS Code) | `~/.codex*/sessions/YYYY/MM/DD/rollout-*.jsonl[.zst]`, `~/.codex*/archived_sessions/rollout-*.jsonl[.zst]` | Sessions, prompts, responses, tokens, models, client and reasoning metadata |
| Codex | `~/.codex*/sqlite/codex.db` → `local_thread_catalog.host_id` | Exclusion list for threads hosted remotely; read-only, optional |
| Codex | `~/.codex*/state_5.sqlite` → `threads.tokens_used` | Cross-check only; not a source (see discrepancies) |
| Claude Code | `~/.claude/projects/<project>/<session>.jsonl`, `…/<session>/subagents/agent-*.jsonl` | Sessions, prompts, responses, tokens, models, client and reasoning metadata |
| Claude Code | `cost-state` rows inside transcripts | Cross-check only |

Homes are discovered as `~/.codex` plus `~/.codex-*` directories containing session history. SQLite databases are opened with `mode=ro` and `query_only`; as WAL readers they still share the `-shm` index. Credentials, prompt history, request payloads and file history are never opened.

## Counting rules

**Origin.** Only files in local data folders count. Codex sessions need a known local client (`originator`: `Codex Desktop`, `codex_work_desktop`, `codex_vscode`, `codex-tui`, `codex_cli_rs`, `codex_exec`) and must not be listed under a non-local catalog host. Claude rows need a known local `entrypoint` (`cli`, `claude-vscode`, `claude-desktop`, `sdk-*`). Everything else is excluded and counted by reason. Threads that the Codex catalog lists as hosted by ChatGPT have no local rollout.

**Sessions.** A session is human-started: Codex `thread_source` `user`, `chatgpt_handoff` or `voice_chat`; Claude main transcripts. Subagent and automatic-review sessions are not sessions, but their responses and tokens count. A session counts in a period when it has at least one counted prompt or response there, and is counted once per period and filter. Daily, weekly, monthly or per-account counts must never be summed into a larger period.

**Human prompts.**
- Codex: `item_completed` items of type `UserMessage` in main sessions, keyed by session + item ID, because older item IDs are per-session ordinals (`item-N`). Follow-up messages sent while a turn runs are prompts too. Rollouts without typed items fall back to user messages that are not injected context; these are labelled derived. The real history needed no fallback.
- Claude: user rows marked `origin.kind = "human"`, keyed by row `uuid`. Fork copies keep the `uuid` but receive a new `promptId`. Tool results, meta rows, side chains, command and shell wrappers, and interruption markers are excluded. Older transcripts without the origin marker use that exclusion list and are labelled derived.

**API responses.**
- Codex, direct: one `token_usage_record` per `response_id`.
- Codex, derived: rollouts before per-response records (before September 2026) have only cumulative `token_count` totals. Each change of the total is one derived response, and its tokens are the difference between totals. Repeated totals are skipped. When the counter goes backwards, a new segment starts with that event's `last_token_usage`. A turn with per-response records never also counts its running totals.
- Claude: one response per `requestId`. Rows of the same response (one per content block) are merged, keeping the largest output count. `<synthetic>` error rows are excluded.

**Tokens.**

| Category | Codex | Claude Code |
|---|---|---|
| Input (uncached) | `input_tokens − cached_input_tokens − cache_write_input_tokens` | `input_tokens` |
| Cache read | `cached_input_tokens` | `cache_read_input_tokens` |
| Cache write | Not reported: the field is always 0 in local history and is shown as unavailable | `cache_creation_input_tokens` |
| Output | `output_tokens` (includes reasoning) | `output_tokens` (includes thinking) |
| Reasoning metadata (kept, not shown in core) | `reasoning_output_tokens` | `output_tokens_details.thinking_tokens` when present |
| Total | input + cache read + cache write + output | same |

**Model and metadata.** Codex responses take the model and reasoning effort of their turn's `turn_context`. Claude responses use `message.model` and the row's `effort`. Client metadata is the Codex `originator` (Desktop, VS Code, CLI) or the Claude `entrypoint`. Account identifiers are not collected.

**Ownership of copies.** Forks and subagents copy their parent's turns (Codex) or rows (Claude). A Codex turn belongs to the earliest session containing its `turn_id`; inherited turns are skipped in the copy. A duplicated Claude key belongs to the earliest occurrence. On equal timestamps the ancestor in Claude's `derived-from` lineage wins, because forks copy rows with their original timestamps. Compressed, archived and plain copies of a session collapse on the same keys.

**Days.** Timestamps are UTC; statistics use local calendar days (the time zone of the device). Weeks in the reference are ISO weeks; the UI will follow the DMS first-day setting.

## Real-data results

Two consecutive runs over the complete local history of one device (several months of Codex rollouts, most of them compressed, and the first day of Claude Code transcripts) took about 14 seconds each and produced identical results. No SQLite file changed during either run. One log changed during the first run: the live transcript of the Claude Code session doing this validation.

The figures describe one person's use and are left out here. They were checked per agent and per local month: sessions, human prompts, direct and derived responses, tokens by category, responses by session kind, and models. Codex reports no cache writes.

Sessions that span a month boundary make the sum of the monthly sessions larger than the distinct sessions of all time. Summing period counts would double count them.

## Cross-checks against the agents' own figures

| Check | Result |
|---|---|
| Codex: our tokens vs Codex's growth reported in each rollout (main and other non-inheriting sessions) | Every session exact |
| Codex: subagent and review sessions, own records or own + skipped inherited | All exact |
| Codex: per-response records vs running totals, files with both | Running totals are 0.18% low on response count and 0.47% low on tokens. This is the measured accuracy of the derived figures. |
| Codex: `state_5.sqlite` `tokens_used` | 95% exact. Almost all mismatches equal an earlier running total of the same thread, so the index is stale. The rollouts remain authoritative. |
| Claude: `cost-state` per session and model (3 sessions record it) | 1 of 6 rows matches exactly: the Opus row of the only session with neither an interruption nor an away summary. The 5 differences are explained under limitations 3–5. |

Codex reports cumulative totals that can include history from before the file (mostly in automatic-review threads). Comparisons therefore use the growth inside each file, not the final cumulative number.

## Discrepancies and limitations

1. **Derived Codex history.** Before September 2026, Codex logs have no per-response records. Older responses and tokens are derived from running totals, measured at about 0.2% (responses) and 0.5% (tokens) low. They are labelled derived and kept separate from direct figures.
2. **Carried-over Codex totals.** Tokens that Codex counted before a rollout began have no response records on this device. They are not counted or estimated.
3. **Claude auxiliary requests are not in transcripts.** Background Haiku requests (titles and summaries) never appear as transcript responses.
4. **Claude away summaries (probable).** One session's Opus total is above its transcript, mostly by cache reads. It is the only session with both `cost-state` and an away summary, which writes no response row, so the summary request is the likely cause. With one example, this is not proven.
5. **Interrupted Claude responses.** An interrupted response keeps its partial output count: 8 output tokens instead of 475 in one case.
6. **Short Claude retention.** Claude Code keeps local transcripts for 30 days by default; today's history covers one day. Imported data becomes the only copy once Claude deletes its logs.
7. **Codex cache writes** are always 0 in local logs and are reported as unavailable.
8. **Unreadable input.** 6 malformed Codex lines and 33 `token_count` events without usage were skipped. 3 incomplete last lines belong to live files and are read once completed. 2 records before a session's first turn (ChatGPT handoff threads) were skipped.
9. **Sessions without activity.** Human-started Codex sessions without a prompt or response are not counted.
10. **Client distribution** is only partly separable: Codex Desktop also writes `source: vscode`, so clients come from `originator`. Client data is stored but not shown in the core.

## Synthetic fixtures and automated tests

`tests/ai_fixtures.py` builds invented Codex and Claude homes reproducing every rule above:
- per-response and running-total sessions, including repeats, a counter reset, a superseded turn, a malformed line and a half-written last line;
- plain, compressed and archived copies of one session;
- a forked subagent with inherited turns, and a review session with a carried-over total;
- remote-hosted and unknown-client sessions, with a WAL catalog under an open write transaction;
- a session spanning two days, and a file without metadata;
- Claude split rows, a fork copy, a subagent, a synthetic error row, a remote entry point and an older transcript format.

`tests/test_ai_reference.py` checks hand-computed expectations, makes the fixture logs read-only while counting, verifies their hashes afterwards, and confirms the output contains no IDs, paths or text. Six deliberately broken rules were each caught by the tests.

Run the real-data report (read-only, aggregates only):

```bash
python3 -m tests.ai_reference.report --json /tmp/ai-reference.json
```

## Requirements for Phase 2

The importer is a separate implementation and must reproduce these results:
- every metric matches the reference for every local day, week, month, year and all time;
- direct and derived values stay separate;
- re-imports, restarts, compression moves and fork copies never change totals.

## Importer, statistics and interface validation (Phases 2–5)

All real-data runs below used a disposable archive (`XDG_STATE_HOME` in a temporary folder) and read the agent logs read-only on 2026-12-08. The live plugin archive was not opened.

**Parity.** `python3 -m tests.ai_parity` imports twice and compares the archive with the reference counter for every local day, ISO week, month, year, all time and model, for both agents. Result: **0 differences** for Codex and Claude Code. The second import changed 0 files. Codex figures were the same as in Phase 1. Claude Code figures grew with the live session and matched the reference at each run.

Two defects were found and fixed while reaching parity:
- A fork copied a parent's `token_count` running total into an inherited turn under a key the parent did not share, adding one calculated response. Turn ownership (`ai_turns`) now makes only the earliest session containing a turn eligible.
- A first full import took 250 seconds because the planner scanned all events for each touched key. A plain index on the turn scope and fixed join order bring it to **15.7 seconds** for the whole local history.

**Statistics.** Real-data query times with about 60,000 records: all-time overview 585 ms, year 577 ms, month by agent 170 ms, models 316 ms, one day 70 ms, import status 82 ms. Through the window on a copy of that archive: Today 0.2 s, all-time overview 0.8 s, agents 0.7 s, models 0.4 s, one model 0.4 s, accounts under 0.1 s.

**Backups.** A version-12 backup of the real-data archive took 429 ms (21 MB, about 60,000 AI records). It contained no home-directory paths, and its only strings were model names, client and effort labels, dates and digests (longest 78 characters). Restoring it gave identical records; a reimport afterwards took 15.6 seconds and still had 0 differences from the reference.

**Automated tests.** `tests/test_ai_import.py`, `tests/test_ai_reports.py` and `tests/test_ai_accounts.py` (27 tests) cover parity on the fixtures, reimport, fork ownership, an import killed and resumed, live appends superseding running totals, compressed and deleted logs, catalog reclassification, a clear or restore during an import, unchanged source files, an archive without prompt text, the schema-11 upgrade, period statistics, filters, comparisons, chart gaps, attribution, overlapping periods, account deletion, bills, backup round trips, a restored record competing with a fork copy, older restores and invalid backups. Turning off each of seven safeguards (turn ownership, retraction, lineage, superseding, preserving on older restore, the clear floor, restored-record competition) made at least one test fail.

`tests/check_ai_ui.py` opens the normal window with HOME pointing at an empty folder, checks the empty state, then adds the invented logs and checks import, totals, filters, neutral comparisons, calculated and unreported values, agents, import status, model detail, account editing, an overlap error, bills, account deletion and a narrow window. Removing the neutral comparison colours made it fail.
